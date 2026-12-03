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
from crt_forwarders import PROVIDERS
WIN32_ROUTES=json.loads(Path(__file__).with_name("win32-forwarders.json").read_text())["routes"]
CRT_ALIASES={p["original"].lower():p["alias"]for p in PROVIDERS}
KERNEL_IMAGES=json.loads(Path(__file__).with_name("kernel-bindings.json").read_text())["images"]
KERNEL_SYMBOLS=sorted(set(s for values in KERNEL_IMAGES.values()for s in values))

BUILD = '6.22-CL-4538154'
ORIGINAL_SHA = '5f1e458509f3eda496c5d8caa9b963702423e8a86418ca1776f7ee4e84472a80'
NATIVE_ADAPTERS=frozenset(('SetThreadName','GetConsoleType'))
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
    crt_edits=[]
    for descriptor in image.DIRECTORY_ENTRY_IMPORT:
        alias=CRT_ALIASES.get(descriptor.dll.decode().lower())
        if alias is None:continue
        before=descriptor.dll+b'\0';after=alias.encode()+b'\0';at=image.get_offset_from_rva(descriptor.struct.Name)
        if len(after)>len(before)or original[at:at+len(before)]!=before:raise ValueError('Exact CRT name edit differs')
        modified[at:at+len(before)]=after+b'\0'*(len(before)-len(after))
        crt_edits.append(dict(offset=at,before=descriptor.dll.decode(),after=alias))
    if len(crt_edits)!=4:raise ValueError('All four VC140 descriptors required')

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
    expected = [('HWKX622.dll' if dll.lower() == 'kernelx.dll' else CRT_ALIASES.get(dll.lower(),dll), names) for dll, names in before]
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
    for name in KERNEL_SYMBOLS:
        exports.append(' '+name+'='+('HW622_'+name if name in FILE_CALLS or name in NATIVE_ADAPTERS else (WIN32_ROUTES[name][:-4]+'.'+name if name in WIN32_ROUTES else 'kernelx.'+name)))
    definition.write_text('\n'.join(exports)+'\n')
    result = dict(build=BUILD, originalSha256=ORIGINAL_SHA,
        preparedSha256=hashlib.sha256(modified).hexdigest(), bytes=len(modified),
        originalEntryRva=hex(image.OPTIONAL_HEADER.AddressOfEntryPoint),
        executableSectionsChanged=False, nativeTlsChanged=False,
        importBindingsBefore=sum(len(names) for _, names in before),
        importBindingsAfter=sum(len(names) for _, names in after),
        redirectedBindings=len(symbols), protectedFileOperations=sorted(FILE_CALLS),
        genuineKernelForwarders=sum(n not in FILE_CALLS and n not in NATIVE_ADAPTERS and n not in WIN32_ROUTES for n in KERNEL_SYMBOLS),
        nativeAbiAdapters=sorted(NATIVE_ADAPTERS),genuineWin32Forwarders=sum(n not in FILE_CALLS and n in WIN32_ROUTES for n in KERNEL_SYMBOLS),crtBindingsRouted=sum(len(p["symbols"])for p in PROVIDERS),crtProviderEdits=crt_edits,
        untouchedProviders=[dll for dll, _ in before if dll.lower() != 'kernelx.dll' and dll.lower() not in CRT_ALIASES],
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

def prepare_dependency(source,destination):
    source,destination=map(Path,(source,destination))
    if destination.exists():raise ValueError('Fresh dependency output required')
    original=source.read_bytes();image=pefile.PE(data=original,fast_load=True);image.parse_data_directories(directories=[1])
    known={'GameChat2.dll':('9d2c7f4adf178a2d2d38c446d827a44a41fbd7b92f0481c4144120873b8694b6',131),'Microsoft.Xbox.Services.dll':('2cc753e4fdfcde309de81edd87e4bd24a4b49f74ac6d38fb42d51adfb4a91bd9',486)}
    expected,count=known[source.name]
    if hashlib.sha256(original).hexdigest()!=expected:raise ValueError('Exact original native dependency required')
    descriptors=[d for d in image.DIRECTORY_ENTRY_IMPORT if d.dll.lower()==b'kernelx.dll']
    if len(descriptors)!=1 or [i.name.decode()for i in descriptors[0].imports]!=KERNEL_IMAGES[source.name]:raise ValueError('Original dependency kernel inventory differs')
    modified,record=normalize(original);at=image.get_offset_from_rva(descriptors[0].struct.Name)
    if original[at:at+12]!=b'kernelx.dll\0':raise ValueError('Original kernel descriptor bytes differ')
    modified[at:at+12]=b'HWKX622.dll\0';record['checksum']=checksum(modified,record['checksumOffset'])
    after=pefile.PE(data=modified,fast_load=True);after.parse_data_directories(directories=[1]);actual=[(d.dll.decode(),[i.name.decode()for i in d.imports])for d in after.DIRECTORY_ENTRY_IMPORT];before=[(d.dll.decode(),[i.name.decode()for i in d.imports])for d in image.DIRECTORY_ENTRY_IMPORT]
    if actual!=[('HWKX622.dll'if n.lower()=='kernelx.dll'else n,v)for n,v in before]or sum(len(v)for n,v in actual)!=count:raise ValueError('Unexpected native dependency import edit')
    for section in image.sections:
        if section.Characteristics&0x20000000:
            start=section.PointerToRawData;end=start+section.SizeOfRawData
            if modified[start:end]!=original[start:end]:raise ValueError('Native dependency executable code changed')
    destination.write_bytes(modified);image.close();after.close();return dict(record,importProviderChangedFrom='kernelx.dll',importProviderChangedTo='HWKX622.dll',bindings=count,sha256=hashlib.sha256(modified).hexdigest())
