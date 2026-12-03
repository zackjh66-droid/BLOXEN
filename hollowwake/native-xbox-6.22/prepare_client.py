"""Privately patch exact Xbox file imports and pinned game-service defaults.

This does not change entry/TLS/text or emulate native graphics/title memory.
No service identity, signature verification, launcher check or login is bypassed.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import pefile
from normalize_image import normalize,checksum

BUILD = '6.22-CL-4538154'
ORIGINAL_SHA = '5f1e458509f3eda496c5d8caa9b963702423e8a86418ca1776f7ee4e84472a80'
FILE_CALLS = frozenset(('CreateFile2', 'CreateFileW', 'GetFileAttributesExW',
    'FindFirstFileExW', 'FindFirstFileW', 'DeleteFileW', 'RemoveDirectoryW',
    'CreateDirectoryW', 'SetFileAttributesW', 'MoveFileExW'))

def prepare(source, destination, definition, report):
    source, destination, definition, report = map(Path, (source, destination, definition, report))
    if destination.exists() or definition.exists() or report.exists():
        raise ValueError('Fresh private outputs required; never overwrite a release')
    original = source.read_bytes()
    if hashlib.sha256(original).hexdigest() != ORIGINAL_SHA:
        raise ValueError('Exact verified Xbox 6.22 executable required')
    image = pefile.PE(data=original, fast_load=True)
    image.parse_data_directories(directories=[1])
    if image.FILE_HEADER.Machine != 0x8664 or image.OPTIONAL_HEADER.AddressOfEntryPoint != 0x17fa1ec:
        raise ValueError('Native Xbox entry metadata differs')
    entries = [d for d in image.DIRECTORY_ENTRY_IMPORT if d.dll.lower() == b'kernelx.dll']
    if len(entries) != 1:
        raise ValueError('Exact main-image kernel provider descriptor required')
    entry = entries[0]
    symbols = [i.name.decode('ascii') if i.name else '#' + str(i.ordinal) for i in entry.imports]
    if len(symbols) != 133 or not FILE_CALLS.issubset(symbols):
        raise ValueError('Native kernel import inventory differs')
    if any(not re.fullmatch(r'[A-Za-z0-9_?@$]+', s) for s in symbols):
        raise ValueError('Unsupported native export syntax')
    offset = image.get_offset_from_rva(entry.struct.Name)
    old, new = b'kernelx.dll\0', b'HWKX622.dll\0'
    if len(old) != len(new) or original[offset:offset+len(old)] != old:
        raise ValueError('Exact same-size import-name edit required')
    modified,format_record = normalize(original)
    modified[offset:offset+len(old)] = new
    host_plan=json.loads((Path(__file__).parent/'service-hosts.json').read_text())
    if host_plan['sourceClientSha256']!=ORIGINAL_SHA or host_plan['build']!=BUILD or host_plan['target']!='hollowwake.jihnjohn10.chatgpt.site':
        raise ValueError('Pinned native service routing plan differs')
    host_edits=[]
    for host,count in host_plan['hosts'].items():
        encoded=host.encode('utf-16-le')+b'\0\0'
        target=host_plan['target'].encode('utf-16-le')+b'\0\0'
        if len(target)>len(encoded) or original.count(encoded)!=count:
            raise ValueError('Exact native service literal inventory differs: '+host)
        search=0
        for _ in range(count):
            at=original.index(encoded,search);search=at+len(encoded)
            section=image.get_section_by_rva(image.get_rva_from_offset(at))
            if section is None or section.Characteristics&0x20000000 or not section.Characteristics&0x40000000 or section.Characteristics&0x80000000:
                raise ValueError('Native service edit is not confined to read-only data')
            modified[at:at+len(encoded)]=target+b'\0'*(len(encoded)-len(target))
            host_edits.append(dict(offset=at,before=host,after=host_plan['target'],bytes=len(encoded)))
    format_record['checksum']=checksum(modified,format_record['checksumOffset'])
    checked = pefile.PE(data=modified, fast_load=True)
    checked.parse_data_directories(directories=[1])
    before = [(d.dll.decode(), [i.name.decode() if i.name else '#'+str(i.ordinal) for i in d.imports]) for d in image.DIRECTORY_ENTRY_IMPORT]
    after = [(d.dll.decode(), [i.name.decode() if i.name else '#'+str(i.ordinal) for i in d.imports]) for d in checked.DIRECTORY_ENTRY_IMPORT]
    expected = [('HWKX622.dll' if dll.lower() == 'kernelx.dll' else dll, names) for dll, names in before]
    if after != expected or checked.OPTIONAL_HEADER.AddressOfEntryPoint != image.OPTIONAL_HEADER.AddressOfEntryPoint:
        raise ValueError('Unintended native import/entry change')
    # All executable/TLS bytes must remain byte-for-byte original.
    for section in image.sections:
        if section.Characteristics & 0x20000000:
            start, end = section.PointerToRawData, section.PointerToRawData + section.SizeOfRawData
            if modified[start:end] != original[start:end]:
                raise ValueError('Executable section changed')
    tls = image.OPTIONAL_HEADER.DATA_DIRECTORY[9]
    if tls.Size and modified[image.get_offset_from_rva(tls.VirtualAddress):image.get_offset_from_rva(tls.VirtualAddress)+tls.Size] != original[image.get_offset_from_rva(tls.VirtualAddress):image.get_offset_from_rva(tls.VirtualAddress)+tls.Size]:
        raise ValueError('Native TLS metadata changed')
    for p in (destination, definition, report):
        p.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(modified)
    exports = ['LIBRARY HWKX622.dll', 'EXPORTS']
    for name in symbols:
        exports.append(' '+name+'='+('HW622_'+name if name in FILE_CALLS else 'kernelx.'+name))
    definition.write_text('\n'.join(exports)+'\n')
    result = dict(build=BUILD, originalSha256=ORIGINAL_SHA,
        preparedSha256=hashlib.sha256(modified).hexdigest(), bytes=len(modified),
        originalEntryRva=hex(image.OPTIONAL_HEADER.AddressOfEntryPoint),
        executableSectionsChanged=False, nativeTlsChanged=False,
        importBindingsBefore=sum(len(names) for _, names in before),
        importBindingsAfter=sum(len(names) for _, names in after),
        redirectedBindings=len(symbols), protectedFileOperations=sorted(FILE_CALLS),
        genuineKernelForwarders=len(symbols)-len(FILE_CALLS),
        untouchedProviders=[dll for dll, _ in before if dll.lower() != 'kernelx.dll'],
        edits=[dict(offset=offset, before=old[:-1].decode(), after=new[:-1].decode())]+host_edits,
        gameServiceLiteralsRouted=len(host_edits),
        nativeFormatConversion=format_record,
        platformIdentityOrTlsValidationChanged=False,
        nativeProviderAvailabilityMeasured=False, gameExecuted=False, xboxTested=False)
    report.write_text(json.dumps(result, indent=2)+'\n')
    return result

if __name__ == '__main__':
    parser=argparse.ArgumentParser()
    for name in ('source', 'destination', 'definition', 'report'):parser.add_argument(name)
    args=parser.parse_args()
    prepare(args.source,args.destination,args.definition,args.report)
