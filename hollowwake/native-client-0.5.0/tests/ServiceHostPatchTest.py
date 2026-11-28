"""Owned PE data fixtures. No proprietary client files or game execution."""
import hashlib
import importlib.util
from pathlib import Path
import struct
import tempfile
import unittest

module_path = Path(__file__).resolve().parents[1]/'private-package'/'patch_service_hosts.py'
spec = importlib.util.spec_from_file_location('service_hosts', module_path)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

def image(payload, executable=False):
    align = lambda n: (n+511)&~511
    size = align(len(payload))
    raw = bytearray(0x400+size)
    raw[:2] = b'MZ'
    struct.pack_into('<I',raw,60,0x80)
    raw[0x80:0x84] = b'PE\0\0'
    struct.pack_into('<HHIIIHH',raw,0x84,0x8664,2,0,0,0,240,0x2022)
    opt=0x98
    struct.pack_into('<H',raw,opt,0x20b)
    struct.pack_into('<I',raw,opt+16,0x1000)
    struct.pack_into('<Q',raw,opt+24,0x140000000)
    struct.pack_into('<II',raw,opt+32,0x1000,0x200)
    struct.pack_into('<II',raw,opt+56,(0x2000+size+4095)&~4095,0x200)
    struct.pack_into('<I',raw,opt+108,16)
    for at,name,vs,va,rs,rp,flags in [
        (0x188,b'.text',1,0x1000,0x200,0x200,0x60000020),
        (0x1b0,b'.rdata',len(payload),0x2000,size,0x400,0x60000040 if executable else 0x40000040),
    ]:
        raw[at:at+8]=name.ljust(8,b'\0')
        struct.pack_into('<4I',raw,at+8,vs,va,rs,rp)
        struct.pack_into('<I',raw,at+36,flags)
    raw[0x200]=0xc3
    raw[0x400:0x400+len(payload)]=payload
    return bytes(raw)

def literal(text,encoding):
    return text.encode(encoding)+(b'\0\0' if encoding=='utf-16-le' else b'\0')

def fixture(encoding='ascii',missing=None,executable=False,legacy_count=27):
    legacy=['account-public-service-prod.ol.epicgames.com','account-public-service-stage.ol.epicgames.com']
    legacy += ['fortnite-public-service-test%d.ol.epicgames.com'%n for n in range(25)]
    payload=b''.join(literal(x,'utf-16-le') for x in legacy[:legacy_count])
    urls=[]
    for host in sorted(module.OBSERVED_ACCOUNT_HOSTS):
        if host==missing:continue
        text='https://'+host+'/account/api/oauth/token?owned=1'
        urls.append(text);payload+=literal(text,encoding)
    unrelated='https://datarouter.ol.epicgames.com/datarouter/api'
    lookalike='https://account-public-service-prod03.ol.epicgames.com.evil.example/account/api/oauth/token'
    payload+=literal(unrelated,'ascii')+literal(lookalike,'ascii')
    return image(payload,executable),urls,unrelated,lookalike

class ServiceHostPatch(unittest.TestCase):
    def run_patch(self,raw):
        temporary=tempfile.TemporaryDirectory();self.addCleanup(temporary.cleanup)
        path=Path(temporary.name)/'owned.dll';path.write_bytes(raw)
        result=module.patch(path,hashlib.sha256(raw).hexdigest())
        return path.read_bytes(),result

    def test_ascii_full_oauth_urls_keep_paths_and_original_instructions(self):
        raw,urls,unrelated,lookalike=fixture()
        changed,result=self.run_patch(raw)
        self.assertEqual(len(changed),len(raw))
        self.assertEqual(changed[0x200:0x400],raw[0x200:0x400])
        self.assertEqual(result['legacyBareUtf16Literals'],27)
        for url in urls:
            expected=module.rewrite_literal(url)[0]
            self.assertIn(literal(expected,'ascii'),changed)
            self.assertNotIn(literal(url,'ascii'),changed)
        self.assertIn(literal(unrelated,'ascii'),changed)
        self.assertIn(literal(lookalike,'ascii'),changed)
        self.assertFalse(result['tlsValidationDisabled'])
        self.assertFalse(result['nativeClientLoginTested'])

    def test_utf16_full_oauth_urls_keep_paths(self):
        raw,urls,_,_=fixture('utf-16-le')
        changed,result=self.run_patch(raw)
        for url in urls:self.assertIn(literal(module.rewrite_literal(url)[0],'utf-16-le'),changed)
        self.assertEqual(len(result['changes']),29)

    def test_missing_runtime_origin_rejects_without_partial_write(self):
        host=next(iter(module.OBSERVED_ACCOUNT_HOSTS))
        raw,_,_,_=fixture(missing=host)
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'owned.dll';path.write_bytes(raw)
            with self.assertRaisesRegex(ValueError,'Observed OAuth origins absent'):
                module.patch(path,hashlib.sha256(raw).hexdigest())
            self.assertEqual(path.read_bytes(),raw)

    def test_executable_literals_rejected(self):
        raw,_,_,_=fixture(executable=True)
        with self.assertRaisesRegex(ValueError,'nonexecutable'):
            self.run_patch(raw)

    def test_missing_static_origin_is_reported_with_explicit_native_config_route(self):
        host='account-public-service-prod.ak.epicgames.com'
        raw,_,_,_=fixture(missing=host)
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'owned.dll';path.write_bytes(raw)
            result=module.patch(path,hashlib.sha256(raw).hexdigest(),config_policy=module.CONFIG_POLICY)
            self.assertEqual(result['originsAbsentFromStaticLiterals'],[host])
            self.assertNotIn(host,result['observedAccountOriginsPatched'])
            self.assertTrue(result['nativeConfigurationRequired'])
            self.assertFalse(result['nativeConfigurationConsumedByGame'])
            self.assertFalse(result['nativeClientLoginTested'])

    def test_unknown_native_config_route_is_rejected(self):
        with self.assertRaisesRegex(ValueError,'Unknown native service configuration policy'):
            module.patch('not-opened.dll',config_policy='just-ignore-missing-hosts')

    def test_legacy_inventory_remains_required(self):
        raw,_,_,_=fixture(legacy_count=26)
        with self.assertRaisesRegex(ValueError,'legacy service inventory'):
            self.run_patch(raw)

    def test_uri_authority_only_and_https_preserved(self):
        host='account-public-service-prod03.ol.epicgames.com'
        self.assertIsNone(module.rewrite_literal('http://'+host+'/account/api/oauth/token'))
        self.assertIsNone(module.rewrite_literal('https://'+host+'.evil.example/path'))
        url='https://'+host+':443/account/api/oauth/token?next='+host
        result=module.rewrite_literal(url)[0]
        self.assertEqual(result,'https://'+module.TARGET+':443/account/api/oauth/token?next='+host)

    def test_wrong_input_hash_rejected(self):
        raw,_,_,_=fixture()
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'owned.dll';path.write_bytes(raw)
            with self.assertRaisesRegex(ValueError,'Unexpected exact converted client'):
                module.patch(path,'0'*64)
            self.assertEqual(path.read_bytes(),raw)

if __name__=='__main__':unittest.main()
