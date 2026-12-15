#!/usr/bin/env python3
"""Credential-free real DNS/TLS/WebSocket probes against the installed LAN relay."""
import argparse,base64,hashlib,http.client,json,os,socket,ssl,struct

def name_wire(name):
 return b''.join(bytes([len(x)])+x.encode('ascii') for x in name.rstrip('.').split('.'))+b'\0'
def skip_name(data,pos):
 for _ in range(128):
  n=data[pos];pos+=1
  if n==0:return pos
  if n&192==192:return pos+1
  if n>63:raise ValueError('invalid DNS label')
  pos+=n
 raise ValueError('DNS name too long')
def exact(s,n):
 out=b''
 while len(out)<n:
  b=s.recv(n-len(out))
  if not b:raise EOFError('short response')
  out+=b
 return out
def query(server,host,typ=1,tcp=False,source=None):
 ident=struct.unpack('!H',os.urandom(2))[0]
 wire=struct.pack('!6H',ident,256,1,0,0,0)+name_wire(host)+struct.pack('!HH',typ,1)
 with socket.socket(socket.AF_INET,socket.SOCK_STREAM if tcp else socket.SOCK_DGRAM) as s:
  s.settimeout(12)
  if source:s.bind((source,0))
  s.connect((server,53))
  if tcp:s.sendall(struct.pack('!H',len(wire))+wire);data=exact(s,struct.unpack('!H',exact(s,2))[0])
  else:s.send(wire);data=s.recv(65535)
 rid,flags,qd,an,ns,ar=struct.unpack('!6H',data[:12]);assert rid==ident and flags&32768
 pos=12
 for _ in range(qd):pos=skip_name(data,pos)+4
 answers=[]
 for _ in range(an):
  pos=skip_name(data,pos);rt,cl,ttl,size=struct.unpack('!HHIH',data[pos:pos+10]);pos+=10;value=data[pos:pos+size];pos+=size
  if rt==1 and size==4:answers.append(socket.inet_ntoa(value))
 return flags&15,an,answers

def tls_probe(server,host,path,websocket=False):
 with socket.create_connection((server,443),timeout=15) as raw:
  with ssl.create_default_context().wrap_socket(raw,server_hostname=host) as s:
   s.settimeout(15)
   headers=f'GET {path} HTTP/1.1\r\nHost: {host}\r\n'
   if websocket:
    key=base64.b64encode(os.urandom(16)).decode()
    headers+=f'Connection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: {key}\r\n'
   else:headers+='Connection: close\r\n'
   s.sendall((headers+'\r\n').encode());r=http.client.HTTPResponse(s);r.begin()
   if websocket:
    assert r.status==101,(host,r.status)
    accept=base64.b64encode(hashlib.sha1((key+'258EAFA5-E914-47DA-95CA-C5AB0DC85B11').encode()).digest()).decode()
    assert r.getheader('Sec-WebSocket-Accept')==accept
   else:
    assert r.status==200,(host,r.status)
    data=json.loads(r.read(65536));assert data.get('url')=='wss://gateway.discord.gg'
   return {'host':host,'http':r.status,'tls':s.version(),'verifiedCertificate':True}

def main():
 p=argparse.ArgumentParser();p.add_argument('--server',required=True);p.add_argument('--dns-only',action='store_true');a=p.parse_args();results={}
 for tcp in [False,True]:
  code,n,ips=query(a.server,'discord.com',tcp=tcp);assert code==0 and ips==[a.server],(code,n,ips)
  results['discordDNS'+('TCP' if tcp else 'UDP')]=ips
 for typ in [28,65,64]:
  code,n,ips=query(a.server,'discord.com',typ);assert code==0 and n==0,(typ,code,n)
 code,n,ips=query(a.server,'example.com');assert code==0 and len(ips)>0;(results.update(normalDNS=ips))
 if not a.dns_only:
  results['rest']=tls_probe(a.server,'discord.com','/api/v10/gateway')
  results['websocket']=tls_probe(a.server,'gateway.discord.gg','/?v=10&encoding=json',True)
 print(json.dumps(results,indent=2))
if __name__=='__main__':main()
