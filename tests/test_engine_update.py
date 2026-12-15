import importlib.util,pathlib,plistlib,tempfile,unittest
from unittest.mock import patch
spec=importlib.util.spec_from_file_location('engine_update',pathlib.Path(__file__).resolve().parents[1]/'scripts'/'update_engine.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class EngineUpdateTest(unittest.TestCase):
 def test_crash_recovery_at_every_publish_boundary(self):
  for boundary in (1,2,3):
   with self.subTest(boundary=boundary),tempfile.TemporaryDirectory() as tmp:
    root=pathlib.Path(tmp);engine=root/'engine';engine.write_bytes(b'old');source=root/'candidate';source.write_bytes(b'new');receipt=root/'receipt.plist';receipt.write_bytes(plistlib.dumps({'EngineSHA256':m.digest(engine),'AppSHA256':'unchanged'}));tx=m.EngineTransaction(engine,receipt,root/'.pending')
    replace=m.os.replace;count=0
    def interrupted(a,b):
     nonlocal count
     replace(a,b)
     if pathlib.Path(b) in (engine,receipt,tx.pending/'previous'):
      count+=1
      if count==boundary:raise KeyboardInterrupt()
    with patch.object(m.os,'replace',side_effect=interrupted):
     with self.assertRaises(KeyboardInterrupt):tx.apply(source)
    tx.recover()
    result=plistlib.loads(receipt.read_bytes());self.assertEqual(result['EngineSHA256'],m.digest(engine));self.assertEqual(result['AppSHA256'],'unchanged');self.assertEqual(engine.read_bytes(),b'old');self.assertFalse(tx.pending.exists())
 def test_health_failure_rolls_back_committed_pair(self):
  with tempfile.TemporaryDirectory() as tmp:
   root=pathlib.Path(tmp);engine=root/'engine';engine.write_bytes(b'old');source=root/'candidate';source.write_bytes(b'new');receipt=root/'receipt.plist';receipt.write_bytes(plistlib.dumps({'EngineSHA256':m.digest(engine)}));tx=m.EngineTransaction(engine,receipt,root/'.pending');tx.apply(source);tx.recover(rollback=True)
   self.assertEqual(engine.read_bytes(),b'old');self.assertEqual(plistlib.loads(receipt.read_bytes())['EngineSHA256'],m.digest(engine))

 def test_prepare_persists_prior_state_before_stopping(self):
  with tempfile.TemporaryDirectory() as tmp:
   root=pathlib.Path(tmp);engine=root/'engine';engine.write_bytes(b'old');source=root/'candidate';source.write_bytes(b'new');receipt=root/'receipt.plist';receipt.write_bytes(plistlib.dumps({'EngineSHA256':m.digest(engine)}));tx=m.EngineTransaction(engine,receipt,root/'.pending')
   tx.prepare(source,True)
   self.assertTrue(m.EngineTransaction(engine,receipt,root/'.pending').prior_running())
   self.assertTrue(tx.recover())
   self.assertEqual(engine.read_bytes(),b'old')
 def test_explicit_verified_commit_keeps_new_helper(self):
  with tempfile.TemporaryDirectory() as tmp:
   root=pathlib.Path(tmp);engine=root/'engine';engine.write_bytes(b'old');source=root/'candidate';source.write_bytes(b'new');receipt=root/'receipt.plist';receipt.write_bytes(plistlib.dumps({'EngineSHA256':m.digest(engine)}));tx=m.EngineTransaction(engine,receipt,root/'.pending');tx.apply(source);tx.commit()
   self.assertEqual(engine.read_bytes(),b'new');self.assertFalse(tx.pending.exists())
