#!/usr/bin/env python3
"""UI-only update with a persistent, locked recovery transaction. No service actions."""
import fcntl,hashlib,json,os,pathlib,plistlib,re,shutil,stat,subprocess,sys,tempfile

def app_hash(app):
 return hashlib.sha256((app/'Contents'/'MacOS'/'VoiceBridge').read_bytes()).hexdigest()
def atomic_bytes(path,data):
 fd,tmp=tempfile.mkstemp(prefix='.ui-atomic-',dir=path.parent)
 try:
  with os.fdopen(fd,'wb') as f:f.write(data);f.flush();os.fsync(f.fileno());os.fchmod(f.fileno(),0o644)
  os.replace(tmp,path)
 finally:
  if os.path.exists(tmp):os.unlink(tmp)
MARKER=b'tr.voicebridge.relay.ui-update.v1'
def copy_candidate(source,destination):
 source,destination=map(pathlib.Path,(source,destination))
 paths=['Contents/Info.plist','Contents/MacOS/VoiceBridge','Contents/Resources/AppIcon.icns','Contents/_CodeSignature/CodeResources'] + [f'Contents/Resources/{lang}.lproj/InfoPlist.strings' for lang in ('tr','en','ru','zh-Hans')]
 rootfd=os.open(source,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
 try:
  destination.mkdir(mode=0o755)
  for name in paths:
   parts=name.split('/');parent=os.dup(rootfd)
   try:
    for component in parts[:-1]:
     nextfd=os.open(component,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW,dir_fd=parent);os.close(parent);parent=nextfd
    fd=os.open(parts[-1],os.O_RDONLY|os.O_NOFOLLOW,dir_fd=parent)
    with os.fdopen(fd,'rb') as infile:
     if not stat.S_ISREG(os.fstat(infile.fileno()).st_mode):raise RuntimeError('Regular file required')
     target=destination/name;target.parent.mkdir(parents=True,exist_ok=True,mode=0o755)
     with target.open('xb') as outfile:
      shutil.copyfileobj(infile,outfile);os.fchmod(outfile.fileno(),0o755 if name.endswith('/VoiceBridge') else 0o644)
   finally:os.close(parent)
 finally:os.close(rootfd)
class Transaction:
 def __init__(self,app,receipt,pending):self.app,self.receipt,self.pending=map(pathlib.Path,(app,receipt,pending))
 def recover(self):
  if not self.pending.exists():return
  marker=self.pending/'package.marker'
  if marker.is_symlink() or not marker.is_file() or marker.read_bytes()!=MARKER:raise RuntimeError('Unmarked transaction; retained without deletion')
  meta=self.pending/'manifest.json'
  if not meta.exists():
   # No manifest means no publish rename was allowed to start.
   shutil.rmtree(self.pending);return
  data=json.loads(meta.read_text())
  if set(data)!= {'old','new'} or any(not re.fullmatch('[a-f0-9]{64}',v) for v in data.values()):raise RuntimeError('Invalid pending transaction')
  current=app_hash(self.app) if self.app.exists() else None
  receipt=plistlib.loads(self.receipt.read_bytes())
  if current not in (None,data['old'],data['new']):raise RuntimeError('Foreign app replacement; recovery stopped')
  if current==data['new'] and receipt.get('AppSHA256')==data['new']:
   shutil.rmtree(self.pending);return
  backup=self.pending/'previous.app'
  if backup.exists():
   if app_hash(backup)!=data['old']:raise RuntimeError('Invalid backup')
   if self.app.exists():shutil.rmtree(self.app)
   os.replace(backup,self.app)
  elif current!=data['old']:raise RuntimeError('Original application missing')
  original=(self.pending/'receipt.old').read_bytes()
  if plistlib.loads(original).get('AppSHA256')!=data['old']:raise RuntimeError('Invalid receipt backup')
  atomic_bytes(self.receipt,original)
  shutil.rmtree(self.pending)
 def apply(self,source):
  source=pathlib.Path(source)
  self.recover()
  old,new=app_hash(self.app),app_hash(source)
  receipt=plistlib.loads(self.receipt.read_bytes())
  if receipt.get('AppSHA256')!=old:raise RuntimeError('Installed application hash mismatch')
  self.pending.mkdir(mode=0o700)
  atomic_bytes(self.pending/'package.marker',MARKER)
  (self.pending/'receipt.old').write_bytes(self.receipt.read_bytes())
  shutil.copytree(source,self.pending/'new.app')
  # Manifest is durable before publishing; incomplete staging is safe to discard on retry.
  atomic_bytes(self.pending/'manifest.json',json.dumps({'old':old,'new':new}).encode())
  os.replace(self.app,self.pending/'previous.app')
  os.replace(self.pending/'new.app',self.app)
  receipt['AppSHA256']=new
  atomic_bytes(self.receipt,plistlib.dumps(receipt,sort_keys=False))
  shutil.rmtree(self.pending)

def root_owned(path,directory=False):
 st=path.lstat()
 if stat.S_ISLNK(st.st_mode) or st.st_uid!=0 or st.st_mode&0o022:raise RuntimeError('Unsafe root-owned path: '+str(path))
 if directory and not stat.S_ISDIR(st.st_mode):raise RuntimeError('Expected directory')
def validate_app(app):
 if app.is_symlink() or not app.is_dir():raise RuntimeError('Expected application bundle')
 p=plistlib.loads((app/'Contents'/'Info.plist').read_bytes())
 if p.get('CFBundleIdentifier')!='tr.voicebridge.relay.ui':raise RuntimeError('Wrong application identity')
 exe=app/'Contents'/'MacOS'/'VoiceBridge'
 if exe.is_symlink():raise RuntimeError('Executable symlink refused')
 if subprocess.check_output(['/usr/bin/lipo','-archs',str(exe)],text=True).strip()!='arm64':raise RuntimeError('ARM64 required')
 subprocess.run(['/usr/bin/codesign','--verify','--strict',str(app)],check=True)
def main():
 if os.geteuid()!=0 or len(sys.argv)!=2:raise RuntimeError('Administrator required; one application path expected')
 app=pathlib.Path('/Applications/Voice Bridge.app');dest=pathlib.Path('/Library/PrivilegedHelperTools/tr.voicebridge.relay');receipt=dest/'receipt.plist';pending=app.parent/'.voice-bridge-update'
 root_owned(dest,True);root_owned(receipt)
 if plistlib.loads(receipt.read_bytes()).get('Package')!='tr.voicebridge.relay.v1':raise RuntimeError('Wrong install receipt')
 fd=os.open(dest/'.ui-update.lock',os.O_CREAT|os.O_RDWR|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'w') as lock:
  root_owned(dest/'.ui-update.lock');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
  tx=Transaction(app,receipt,pending)
  if pending.exists():root_owned(pending,True)
  tx.recover() # Must precede app existence/hash validation after an interrupted publish.
  root_owned(app,True);validate_app(app)
  source=pathlib.Path(sys.argv[1]);validate_app(source)
  # Prepare a root-owned copy before publishing; source is the reviewed build supplied by the caller.
  stage=pathlib.Path(tempfile.mkdtemp(prefix='ps5discord-ui-',dir='/private/tmp'))
  try:
   candidate=stage/'new.app';copy_candidate(source,candidate)
   validate_app(candidate)
   try:tx.apply(candidate)
   except Exception:
    tx.recover();raise
  finally:shutil.rmtree(stage)
 print('Arayüz güncellendi; ağ servisi ve eski uygulama korundu.')
if __name__=='__main__':main()
