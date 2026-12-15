"""Real filesystem crash-recovery tests; no privileged application paths are touched."""
import importlib.util,pathlib,plistlib,tempfile,unittest
from unittest.mock import patch
spec=importlib.util.spec_from_file_location('update_ui',pathlib.Path(__file__).resolve().parents[1]/'scripts'/'update_ui.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class TransactionTest(unittest.TestCase):
 def test_recovers_every_interrupted_publish_step(self):
  # Missing recovery must fail on each actual app/receipt rename, including completed commit.
  for boundary in (1,2,3):
   with self.subTest(boundary=boundary),tempfile.TemporaryDirectory() as tmp:
    root=pathlib.Path(tmp);app=root/'Applications'/'App.app';new=root/'build'/'New.app';receipt=root/'helper'/'receipt.plist'
    for directory,content in ((app,b'old'),(new,b'new')):
     exe=directory/'Contents'/'MacOS'/'VoiceBridge';exe.parent.mkdir(parents=True);exe.write_bytes(content)
    receipt.parent.mkdir();old=m.app_hash(app);receipt.write_bytes(plistlib.dumps({'AppSHA256':old,'Package':'keep-me'}))
    tx=m.Transaction(app,receipt,root/'Applications'/'.pending')
    original=m.os.replace;count=0
    def interrupted(src,dst):
     nonlocal count
     original(src,dst)
     if pathlib.Path(dst) in (app,tx.pending/'previous.app',receipt):
      count+=1
      if count==boundary:raise KeyboardInterrupt('simulated power interruption')
    with patch.object(m.os,'replace',side_effect=interrupted):
     with self.assertRaises(KeyboardInterrupt):tx.apply(new)
    tx.recover()
    meta=plistlib.loads(receipt.read_bytes());actual=m.app_hash(app)
    self.assertEqual(meta['AppSHA256'],actual);self.assertEqual(meta['Package'],'keep-me')
    self.assertEqual(actual,m.app_hash(new) if boundary==3 else old)
    self.assertFalse(tx.pending.exists())
 def test_refuses_foreign_replacement_during_recovery(self):
  with tempfile.TemporaryDirectory() as tmp:
   root=pathlib.Path(tmp);app=root/'App.app';new=root/'New.app';receipt=root/'receipt.plist'
   for d,b in ((app,b'old'),(new,b'new')):
    p=d/'Contents'/'MacOS'/'VoiceBridge';p.parent.mkdir(parents=True);p.write_bytes(b)
   receipt.write_bytes(plistlib.dumps({'AppSHA256':m.app_hash(app)}));tx=m.Transaction(app,receipt,root/'.pending')
   original=m.os.replace
   def interrupted(src,dst):
    original(src,dst)
    if pathlib.Path(dst)==app:raise KeyboardInterrupt()
   with patch.object(m.os,'replace',side_effect=interrupted):
    with self.assertRaises(KeyboardInterrupt):tx.apply(new)
   (app/'Contents'/'MacOS'/'VoiceBridge').write_bytes(b'foreign')
   with self.assertRaises(RuntimeError):tx.recover()
   self.assertEqual((app/'Contents'/'MacOS'/'VoiceBridge').read_bytes(),b'foreign')

class SafetyTest(unittest.TestCase):
 def test_unmarked_transaction_is_never_deleted(self):
  with tempfile.TemporaryDirectory() as tmp:
   root=pathlib.Path(tmp);pending=root/'.pending';pending.mkdir();foreign=pending/'foreign';foreign.write_text('keep')
   tx=m.Transaction(root/'App.app',root/'receipt.plist',pending)
   with self.assertRaises(RuntimeError):tx.recover()
   self.assertEqual(foreign.read_text(),'keep')
 def test_fixed_file_copy_refuses_links_and_clears_special_modes(self):
  with tempfile.TemporaryDirectory() as tmp:
   root=pathlib.Path(tmp);source=root/'Source.app'
   files=['Contents/Info.plist','Contents/MacOS/VoiceBridge','Contents/Resources/AppIcon.icns','Contents/_CodeSignature/CodeResources'] + [f'Contents/Resources/{lang}.lproj/InfoPlist.strings' for lang in ('tr','en','ru','zh-Hans')]
   for name in files:
    p=source/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b'fixture');p.chmod(0o6755)
   dest=root/'Copy.app';m.copy_candidate(source,dest)
   for name in files:self.assertEqual((dest/name).stat().st_mode&0o7777,0o755 if name.endswith('/VoiceBridge') else 0o644)
   exe=source/'Contents/MacOS/VoiceBridge';exe.unlink();exe.symlink_to(root/'secret')
   (root/'secret').write_bytes(b'secret')
   with self.assertRaises(OSError):m.copy_candidate(source,root/'Rejected.app')

if __name__=='__main__':unittest.main()
