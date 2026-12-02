"""Mutate real final-package reads; no third-party executable is loaded."""
import importlib.util
import sys
from pathlib import Path
from unittest.mock import patch
import zipfile

spec = importlib.util.spec_from_file_location('package_metadata', Path(__file__).with_name('Verify-PackageMetadata.py'))
audit_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit_module)
package, certificate = map(Path, sys.argv[1:])
with zipfile.ZipFile(package) as original:
    main = next(e.filename for e in original.infolist() if e.filename.lower().endswith('.dll'))
    payload = next(e.filename for e in original.infolist() if e.filename.lower().endswith('.json'))

    class MutatedReads:
        def __init__(self, target, offset):
            self.target, self.offset = target, offset
        def __enter__(self):
            return self
        def __exit__(self, *unused):
            pass
        def infolist(self):
            return original.infolist()
        def read(self, name):
            key = name.filename if isinstance(name, zipfile.ZipInfo) else name
            raw = original.read(name)
            if key == self.target:
                changed = bytearray(raw)
                changed[self.offset] ^= 1
                return bytes(changed)
            return raw

    for target, offset, operation in [
        ('AppxSignature.p7x', -1, 'RSA package signature'),
        ('AppxMetadata/CodeIntegrity.cat', -1, 'signed catalog footprint'),
        ('AppxBlockMap.xml', -1, 'signed block-map footprint'),
        (main, 0x40, 'code catalog membership'),
        (payload, 0, 'payload SHA256'),
    ]:
        with patch.object(audit_module.zipfile, 'ZipFile', return_value=MutatedReads(target, offset)):
            try:
                audit_module.audit(package, certificate)
            except Exception as failure:
                # The assertion below also rejects unrelated parser/API failures.
                expected = {'RSA package signature': 'InvalidSignature',
                            'signed catalog footprint': 'signed footprint digest: AppxMetadata/CodeIntegrity.cat',
                            'signed block-map footprint': 'signed footprint digest: AppxBlockMap.xml',
                            'code catalog membership': 'code-integrity membership:',
                            'payload SHA256': 'payload block hash:'}[operation]
                assert type(failure).__name__ == expected or str(failure).startswith(expected), (operation, type(failure).__name__, str(failure))
                print('PASS rejected ' + operation + ' mutation')
            else:
                raise AssertionError('Accepted mutation: ' + operation)
