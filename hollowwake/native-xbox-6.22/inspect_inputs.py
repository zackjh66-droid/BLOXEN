"""Fetch hash-pinned private assessment inputs; never execute game/OS binaries.

The original game remains a native Xbox executable. This is not an EXE-to-DLL
conversion, UWP port, full-content installation or successful client launch.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import zlib


def acquire(plan_path, destination, report_directory):
    plan = json.loads(Path(plan_path).read_text())
    destination, reports = Path(destination), Path(report_directory)
    if destination.exists():
        raise ValueError('New private staging directory required')
    if plan['build'] != '6.22-CL-4538154' or plan['archiveBytes'] != 13418486878:
        raise ValueError('Exact selected native build required')
    destination.mkdir(parents=True)
    reports.mkdir(parents=True, exist_ok=True)
    origin = plan['archiveOrigin']
    if origin != ('https://archive.org/download/fortnite-xbox-one-dumps/'
                  'Fortnite_1.0.453.8154_neutral__d5xxtpggmzx6p.zip'):
        raise ValueError('Unrecognized acquisition source')
    fetched = []
    with tempfile.TemporaryDirectory(prefix='hw-native622-') as temporary:
        temporary = Path(temporary)

        archive_name='Fortnite_1.0.453.8154_neutral__d5xxtpggmzx6p.zip'
        # Archive.org's own item metadata identifies these replicas. They are
        # the same file/build, not a substitute archive or third-party launcher.
        mirrors=[origin]+['https://'+host+'/4/items/fortnite-xbox-one-dumps/'+archive_name
                          for host in ('ia803208.us.archive.org','ia903208.us.archive.org')]
        preferred=0
        def chunk(start, size):
            nonlocal preferred
            end=start+size-1
            body, headers=temporary/'body',temporary/'headers'
            for attempt in range(len(mirrors)):
                current=(preferred+attempt)%len(mirrors)
                body.unlink(missing_ok=True);headers.unlink(missing_ok=True)
                response=subprocess.run([
                    'curl.exe' if os.name=='nt' else 'curl','-sS','--fail',
                    '-L','--max-redirs','3','--max-time','60',
                    '--max-filesize',str(size),'-H',f'Range: bytes={start}-{end}',
                    '-D',str(headers),'-o',str(body),'-w','%{http_code}',mirrors[current],
                ],capture_output=True,text=True)
                ranges=re.findall(r'(?im)^content-range:\s*bytes\s+(\d+)-(\d+)/(\d+)\s*$',headers.read_text() if headers.exists() else '')
                received=body.stat().st_size if body.exists() else 0
                if not response.returncode and response.stdout=='206' and ranges and tuple(map(int,ranges[-1]))==(start,end,plan['archiveBytes']) and received==size:
                    preferred=current;return body.read_bytes()
                print(json.dumps(dict(operation='native-input-range-retry',start=start,bytes=size,
                    received=received,curlExitCode=response.returncode,httpStatus=response.stdout,
                    mirrorIndex=current)),flush=True)
            raise RuntimeError(f'All pinned native archive replicas rejected extent start={start}, bytes={size}; no runtime compatibility result')

        def fetch(start, size):
            if size <= 0 or size > 64 * 1024 * 1024:
                raise ValueError('Bounded member request required')
            result=bytearray()
            while len(result)<size:
                result.extend(chunk(start+len(result),min(4*1024*1024,size-len(result))))
            return bytes(result)

        for entry in plan['files']:
            name = entry['name']
            relative = Path(name.removeprefix('Mount/'))
            if (not name.startswith('Mount/') or relative.is_absolute()
                    or '..' in relative.parts or '\\' in name or ':' in name
                    or entry['method'] != 8 or entry['flags'] != 0
                    or entry['bytes'] > 128 * 1024 * 1024):
                raise ValueError('Invalid selected private member')
            header = fetch(entry['offset'], 512)
            if header[:4] != b'PK\x03\x04':
                raise ValueError('ZIP local header differs')
            length, extra = struct.unpack_from('<HH', header, 26)
            if header[30:30 + length].decode('utf-8') != name:
                raise ValueError('ZIP member name differs')
            raw = fetch(entry['offset'] + 30 + length + extra, entry['compressedBytes'])
            decoder = zlib.decompressobj(-15)
            content = decoder.decompress(raw, entry['bytes'] + 1)
            if (not decoder.eof or decoder.unconsumed_tail or decoder.unused_data
                    or len(content) != entry['bytes']
                    or zlib.crc32(content) != entry['crc32']
                    or hashlib.sha256(content).hexdigest() != entry['sha256']):
                raise ValueError('Private native member integrity differs')
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(content)
            fetched.append({'path': relative.as_posix(), 'bytes': len(content),
                            'sha256': entry['sha256']})
    import pefile
    images = []
    for item in fetched:
        if not item['path'].lower().endswith(('.dll', '.exe')):
            continue
        image = pefile.PE(str(destination / item['path']), fast_load=True)
        try:
            image.parse_data_directories(directories=[1, 13])
            imports = []
            for attribute, kind in [('DIRECTORY_ENTRY_IMPORT', 'normal'),
                                    ('DIRECTORY_ENTRY_DELAY_IMPORT', 'delay')]:
                for descriptor in getattr(image, attribute, []):
                    imports.append({'provider': descriptor.dll.decode('ascii'), 'kind': kind,
                                    'symbols': [symbol.name.decode('ascii') if symbol.name
                                                else '#' + str(symbol.ordinal)
                                                for symbol in descriptor.imports]})
            images.append({'path': item['path'], 'machine': image.FILE_HEADER.Machine,
                           'subsystem': image.OPTIONAL_HEADER.Subsystem, 'imports': imports})
        finally:
            image.close()
    result = {'build': plan['build'], 'privateMembersVerified': fetched, 'images': images,
              'gameExecuted': False, 'xboxTested': False, 'fullContentInstalled': False,
              'production621Changed': False,
              'scope': 'Verified native code and original package metadata only; no OS dump DLLs staged'}
    (reports / 'native-input-assessment.json').write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({'verifiedPrivateFiles': len(fetched), 'nativeImages': len(images),
                      'gameExecuted': False, 'xboxTested': False}))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('plan')
    parser.add_argument('private_directory')
    parser.add_argument('reports')
    args = parser.parse_args()
    acquire(args.plan, args.private_directory, args.reports)
