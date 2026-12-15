#!/usr/bin/env python3
"""Update only the DNS helper; preserve config, tpws, job and previous running state."""
import fcntl,hashlib,json,os,pathlib,plistlib,re,shutil,stat,subprocess,sys,tempfile,time
MARKER=b'tr.voicebridge.relay.engine-update.v1'
def digest(path):return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()
def atomic(path,data,mode=0o644):
 fd,tmp=tempfile.mkstemp(prefix='.engine-atomic-',dir=path.parent)
 try:
  with os.fdopen(fd,'wb') as f:f.write(data);f.flush();os.fsync(f.fileno());os.fchmod(f.fileno(),mode)
  os.replace(tmp,path)
 finally:
  if os.path.exists(tmp):os.unlink(tmp)
class EngineTransaction:
 def __init__(self,engine,receipt,pending):self.engine,self.receipt,self.pending=map(pathlib.Path,(engine,receipt,pending))
 def metadata(self):
  marker=self.pending/'package.marker'
  if marker.is_symlink() or not marker.is_file() or marker.read_bytes()!=MARKER:raise RuntimeError('Unmarked transaction retained')
  manifest=self.pending/'manifest.json'
  if not manifest.exists():return None
  data=json.loads(manifest.read_text())
  if set(data)!={'old','new','wasRunning','verified'} or type(data['wasRunning']) is not bool or type(data['verified']) is not bool or any(not re.fullmatch('[a-f0-9]{64}',data[k]) for k in ('old','new')):raise RuntimeError('Invalid transaction')
  return data
 def prior_running(self):
  data=self.metadata();return None if data is None else data['wasRunning']
 def recover(self,rollback=False):
  if not self.pending.exists():return None
  data=self.metadata()
  if data is None:shutil.rmtree(self.pending);return None
  current=digest(self.engine) if self.engine.exists() else None
  if current not in (None,data['old'],data['new']):raise RuntimeError('Foreign helper replacement retained')
  if not rollback and data['verified'] and current==data['new'] and plistlib.loads(self.receipt.read_bytes()).get('EngineSHA256')==data['new']:
   shutil.rmtree(self.pending);return data['wasRunning']
  previous=self.pending/'previous'
  if previous.exists():
   if digest(previous)!=data['old']:raise RuntimeError('Invalid backup')
   os.replace(previous,self.engine)
  elif current!=data['old']:raise RuntimeError('Previous helper missing')
  saved=(self.pending/'receipt.old').read_bytes()
  if plistlib.loads(saved).get('EngineSHA256')!=data['old']:raise RuntimeError('Invalid receipt backup')
  atomic(self.receipt,saved);shutil.rmtree(self.pending);return data['wasRunning']
 def prepare(self,source,was_running):
  if self.pending.exists():raise RuntimeError('Recover pending transaction first')
  old=digest(self.engine);receipt=plistlib.loads(self.receipt.read_bytes())
  if receipt.get('EngineSHA256')!=old:raise RuntimeError('Installed helper hash mismatch')
  self.pending.mkdir(mode=0o700);atomic(self.pending/'package.marker',MARKER)
  atomic(self.pending/'receipt.old',self.receipt.read_bytes())
  fd=os.open(source,os.O_RDONLY|os.O_NOFOLLOW)
  with os.fdopen(fd,'rb') as src:
   if not stat.S_ISREG(os.fstat(src.fileno()).st_mode):raise RuntimeError('Regular helper required')
   with (self.pending/'new').open('xb') as dst:shutil.copyfileobj(src,dst);os.fchmod(dst.fileno(),0o755);dst.flush();os.fsync(dst.fileno())
  atomic(self.pending/'manifest.json',json.dumps({'old':old,'new':digest(self.pending/'new'),'wasRunning':was_running,'verified':False}).encode())
 def publish(self):
  data=self.metadata()
  if digest(self.engine)!=data['old'] or plistlib.loads(self.receipt.read_bytes()).get('EngineSHA256')!=data['old']:raise RuntimeError('Helper changed during staging')
  os.replace(self.engine,self.pending/'previous');os.replace(self.pending/'new',self.engine)
  receipt=plistlib.loads(self.receipt.read_bytes());receipt['EngineSHA256']=data['new'];atomic(self.receipt,plistlib.dumps(receipt,sort_keys=False))
 def apply(self,source):self.prepare(source,False);self.publish()
 def commit(self):
  data=self.metadata();data['verified']=True
  atomic(self.pending/'manifest.json',json.dumps(data).encode());self.recover()

def owned(path,directory=False):
 s=path.lstat()
 if stat.S_ISLNK(s.st_mode) or s.st_uid!=0 or s.st_mode&0o022 or (directory and not stat.S_ISDIR(s.st_mode)):raise RuntimeError('Unsafe root-owned path')
def verify_binary(path):
 if path.is_symlink() or not path.is_file():raise RuntimeError('Regular helper required')
 if subprocess.check_output(['/usr/bin/lipo','-archs',str(path)],text=True).strip()!='arm64':raise RuntimeError('ARM64 required')
 subprocess.run(['/usr/bin/codesign','--verify','--strict',str(path)],check=True)
JOB='system/tr.voicebridge.relay'
def running():
 p=subprocess.run(['/bin/launchctl','print',JOB],capture_output=True,text=True,check=True)
 return re.search(r'^\s*state = running\s*$',p.stdout,re.M) is not None
def stop():
 if running():subprocess.run(['/bin/launchctl','kill','SIGTERM',JOB],check=True)
 end=time.monotonic()+12
 while running():
  if time.monotonic()>end:raise RuntimeError('Service did not stop; helper retained')
  time.sleep(.1)
def start(require_telemetry=True):
 since=time.time();subprocess.run(['/bin/launchctl','kickstart',JOB],check=True);end=time.monotonic()+18
 while time.monotonic()<end:
  try:
   s=json.loads(pathlib.Path('/private/var/run/tr.voicebridge.relay/status.json').read_text())
   if s['updated']>=int(since) and s['state']=='running' and (not require_telemetry or 'ps5LastSeen' in s):return
   if s['updated']>=int(since) and s['state']=='error':raise RuntimeError(s['message'])
  except (FileNotFoundError,json.JSONDecodeError):pass
  time.sleep(.15)
 raise RuntimeError('Updated helper readiness timeout')
def main():
 if os.geteuid()!=0 or len(sys.argv)!=2:raise RuntimeError('Administrator and one helper path required')
 dest=pathlib.Path('/Library/PrivilegedHelperTools/tr.voicebridge.relay');receipt=dest/'receipt.plist';engine=dest/'voicebridge-relay';pending=dest/'.engine-update'
 owned(dest,True);owned(receipt)
 if plistlib.loads(receipt.read_bytes()).get('Package')!='tr.voicebridge.relay.v1':raise RuntimeError('Wrong install receipt')
 fd=os.open(dest/'.ui-update.lock',os.O_CREAT|os.O_RDWR|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'w') as lock:
  owned(dest/'.ui-update.lock');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
  if pending.exists():owned(pending,True)
  tx=EngineTransaction(engine,receipt,pending);was_running=running()
  if pending.exists():
   prior=tx.prior_running()
   if prior is not None:stop()
   tx.recover()
   if prior: start(require_telemetry=False)
   was_running=running()
  owned(engine);verify_binary(engine)
  stage=pathlib.Path(tempfile.mkdtemp(prefix='ps5discord-engine-',dir='/private/tmp'))
  try:
   candidate=stage/'candidate';fd=os.open(sys.argv[1],os.O_RDONLY|os.O_NOFOLLOW)
   with os.fdopen(fd,'rb') as src:
    if not stat.S_ISREG(os.fstat(src.fileno()).st_mode):raise RuntimeError('Regular source required')
    with candidate.open('xb') as dst:shutil.copyfileobj(src,dst);os.fchmod(dst.fileno(),0o755)
   verify_binary(candidate)
   try:
    tx.prepare(candidate,was_running);stop();tx.publish()
    if was_running:start()
    tx.commit()
   except Exception:
    stop();tx.recover(rollback=True)
    if was_running:start(require_telemetry=False)
    raise
  finally:shutil.rmtree(stage)
 print('PS5 göstergeli DNS motoru güncellendi; önceki açık/kapalı durum korundu.')
if __name__=='__main__':main()
