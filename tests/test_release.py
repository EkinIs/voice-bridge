"""Offline checks for attribution, package identity and opt-in service startup."""
import hashlib
import json
from pathlib import Path
import plistlib
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ReleaseTests(unittest.TestCase):
    def test_vendored_source_identity(self):
        manifest = json.loads((ROOT/'licenses/tpws-origin.json').read_text())
        expected = {str(p.relative_to(ROOT)) for p in (ROOT/'tpws-source').rglob('*') if p.is_file()}
        self.assertEqual(set(manifest['files']), expected | {'licenses/Zapret-MIT.txt'})
        for name, record in manifest['files'].items():
            data = (ROOT/name).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(), record['sha256'], name)
            self.assertEqual(hashlib.sha1(b'blob %d\0' % len(data) + data).hexdigest(), record['gitBlob'], name)

    def test_vendor_notices(self):
        modules = json.loads((ROOT/'licenses/dependencies-index.json').read_text())['modules']
        lock = (ROOT/'source/vendor/modules.txt').read_text().splitlines()
        actual = {line[2:] for line in lock if line.startswith('# ')}
        self.assertEqual(actual, {m['module']+' '+m['version'] for m in modules})
        for m in modules:
            self.assertTrue((ROOT/m['licenseDirectory']/'LICENSE').is_file())

    def test_inactive_job_and_separate_paths(self):
        label = 'tr.voicebridge.relay'
        job = plistlib.loads((ROOT/'scripts'/(label+'.plist')).read_bytes())
        self.assertEqual(job['Label'],label)
        self.assertFalse(job['RunAtLoad'])
        self.assertFalse(job['KeepAlive'])
        self.assertEqual(job['ProgramArguments'],['/Library/PrivilegedHelperTools/'+label+'/voicebridge-relay','--serve'])
        for folder in ['scripts','Sources','packaging','source/cmd']:
            for p in (ROOT/folder).rglob('*'):
                if p.suffix in {'.swift','.sh','.py','.plist','.xml','.go'}:
                    self.assertNotIn('tr.ps5discord.dnsrelay',p.read_text(),p)
                    self.assertNotIn('/Applications/PS5 Discord',p.read_text(),p)
