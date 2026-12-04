"""Read-only comparison of actual packaged game code and an optional Xbox log.

Never load a reference DLL, run a launcher, copy implementations, or emit raw
logs/command lines. No separately downloaded assets are needed to inspect the
code when the pinned manifest contains no native code entries.
"""
import argparse, hashlib, json, re, struct, zipfile
from pathlib import Path
import pefile
from inspect_game_conversion import game, NEO_PACKAGE_SHA, NEO_GAME_SHA


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def exports(pe):
    """Traverse the bounded PE export table, including entries beyond 8192."""
    directory = pe.OPTIONAL_HEADER.DATA_DIRECTORY[0]
    if not directory.VirtualAddress:
        return {}
    data = pe.get_data(directory.VirtualAddress, 40)
    if len(data) != 40:
        raise ValueError('Truncated export directory')
    fields = struct.unpack('<IIHHIIIIIII', data)
    base, count, names, functions, name_rvas, ordinals = fields[5:]
    if count > 100000 or names > count:
        raise ValueError('Invalid export table bounds')
    result = {}
    for index in range(names):
        rva = struct.unpack('<I', pe.get_data(name_rvas + index * 4, 4))[0]
        name = pe.get_string_at_rva(rva, 512)
        ordinal = struct.unpack('<H', pe.get_data(ordinals + index * 2, 2))[0]
        if not name or len(name) >= 512 or ordinal >= count:
            raise ValueError('Invalid named export')
        target = struct.unpack('<I', pe.get_data(functions + ordinal * 4, 4))[0]
        if not target:
            continue
        result[name.decode('ascii')] = target
    return result


def pe(raw):
    image = pefile.PE(data=raw, fast_load=True)
    image.parse_data_directories(directories=[1, 13])
    return image


def proxy_report(raw, required):
    image = pe(raw)
    symbols = exports(image)
    mapped = image.get_memory_mapped_image()
    rows = []
    for name in required:
        target = symbols.get(name)
        row = {'symbol': name, 'exportPresent': target is not None}
        if target is not None:
            entry = image.get_data(target, 6)
            if entry[:2] == b'\xff\x25':
                slot = target + 6 + struct.unpack_from('<i', entry, 2)[0]
                section = image.get_section_by_rva(slot)
                if not section or slot + 8 > len(mapped):
                    raise ValueError('Proxy dispatch slot outside image')
                row.update(dispatch='indirect-slot', slotRva=slot,
                           initialTarget=struct.unpack_from('<Q', mapped, slot)[0],
                           slotWritable=bool(section.Characteristics & 0x80000000))
            else:
                row['dispatch'] = 'other-export'
        rows.append(row)
    return {'requiredSymbols': rows,
            'overrideExports': [name for name in symbols if name.startswith('Shim')],
            'staticImports': [item.dll.decode() for item in getattr(image, 'DIRECTORY_ENTRY_IMPORT', [])],
            'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}


def xbox_log(path):
    text = path.read_text(encoding='utf-8-sig', errors='replace')
    # Whitelisted fields only: never return a command line, grant, user path,
    # account identity, arbitrary exception text or a raw log excerpt.
    version = re.search(r'Hollowwake\.NativeClientExperiment_([0-9.]+)_x64', text, re.I)
    build = re.search(r'LogInit: Build: (\+\+Fortnite\+Release-[0-9.]+-CL-[0-9]+)', text)
    cpu = re.search(r'CPU: (Microsoft Xbox Series [SX] CPU)', text)
    adapter = re.search(r"0\. '(SraKmd_[A-Za-z0-9_]+)' \(Feature Level ([0-9_]+)\)", text)
    denied = re.search(r"Could not store value for 'MachineId'\. Error Code ([0-9]+)", text)
    fatal = 'Attempt to process None/Default__Field before it has been added.'
    return {'sha256': digest(path),
            'packageVersion': version.group(1) if version else None,
            'clientBuild': build.group(1) if build else None,
            'cpu': cpu.group(1) if cpu else None,
            'adapter': adapter.group(1) if adapter else None,
            'featureLevel': adapter.group(2) if adapter else None,
            'd3d11DeviceCreationLogged': 'Creating new Direct3DDevice' in text,
            'd3d11PostCreationTimingLogged': 'LogD3D11RHI: GPU Timing Frequency:' in text,
            'machineIdStorageError': int(denied.group(1)) if denied else None,
            'exitRequestedBeforeFatal': 'FPlatformMisc::RequestExit(0)' in text[:text.find(fatal)] if fatal in text else None,
            'fatal': fatal if fatal in text else None,
            'scope': 'Supplied physical Xbox original game log; not a new execution'}


def inspect(reference, ours, log=None):
    if digest(reference) != NEO_PACKAGE_SHA:
        raise ValueError('Exact supplied Neo package hash differs')
    with zipfile.ZipFile(reference) as archive, zipfile.ZipFile(ours) as own:
        name = 'NeoXS/Binaries/Win64/FortniteClient-Win64-Shipping.dll'
        raw = archive.read(name)
        if hashlib.sha256(raw).hexdigest() != NEO_GAME_SHA:
            raise ValueError('Pinned Neo game DLL differs')
        reference_game = game(raw, name, 'StartFortnite')
        image = pe(raw)
        required = {d.dll.decode(): [s.name.decode() for s in d.imports if s.name]
                    for d in image.DIRECTORY_ENTRY_IMPORT}
        proxies = {}
        for module, symbols in required.items():
            if module.lower().startswith(('uw', 'utb', 'ud39')):
                member = 'NeoXS/Binaries/Win64/' + module
                proxies[module] = proxy_report(archive.read(member), symbols)
        manifest_name = 'CloudDir/K7mQx2VnR8pL4cZtY1sWgH5fUa3NdB.manifest'
        manifest_raw = archive.read(manifest_name)
        manifest = json.loads(manifest_raw)
        code_entries = [f['Filename'] for f in manifest['FileManifestList']
                        if f['Filename'].lower().endswith(('.dll', '.exe'))]
        own_name = '6.21/FortniteGame/Binaries/Win64/Fortnite621.imports.private.dll'
        own_raw = own.read(own_name)
        own_game = game(own_raw, own_name, 'StartHollowwakeClient')
        own_pe = pe(own_raw)
        own_registry = [s.name.decode() for d in own_pe.DIRECTORY_ENTRY_IMPORT
                        if d.dll.lower() == b'advapi32.dll' for s in d.imports
                        if s.name and s.name.startswith(b'Reg')]
        result = {'scope': 'Actual game DLLs and compatibility providers, read-only; no reference execution or code reuse',
                  'referencePackageSha256': NEO_PACKAGE_SHA,
                  'hollowwakePackageSha256': digest(ours),
                  'neoGame': reference_game, 'hollowwakeGame': own_game,
                  'neoRequiredProxyDispatch': proxies,
                  'assetManifest': {'sha256': hashlib.sha256(manifest_raw).hexdigest(),
                                    'build': manifest['BuildVersionString'],
                                    'files': len(manifest['FileManifestList']),
                                    'nativeCodeEntries': code_entries},
                  'hollowwakeDirectRegistryImports': own_registry,
                  'findings': [
                      'Neo uses a converted Win64 game DLL, not the Xbox XDK/ERA executable.',
                      'The actual game entry is an explicit export separate from DLL attachment.',
                      'Its UW* compatibility modules contain runtime-bound dispatch slots; a static export match is insufficient.',
                      'The separate asset manifest supplies no EXE or DLL. The inspected package already supplies game code.',
                      'Hollowwake has an existing independent converted 6.21 route with the same broad architecture.',
                      'The 6.22 native-title activation failure does not establish failure of the converted Win64 route.',
                      'Registry access differs; no claim that Neo fixes MachineId persistence or the later fatal follows from that difference alone.'],
                  'newGameExecution': False, 'newXboxExecution': False}
        if log:
            result['existingXboxEvidence'] = xbox_log(log)
        return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('neo', type=Path)
    parser.add_argument('hollowwake', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--xbox-log', type=Path)
    args = parser.parse_args()
    report = inspect(args.neo, args.hollowwake, args.xbox_log)
    args.output.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({'neoGameSha256': report['neoGame']['sha256'],
                      'hollowwakeGameSha256': report['hollowwakeGame']['sha256'],
                      'assetFiles': report['assetManifest']['files'],
                      'downloadedNativeCodeFiles': len(report['assetManifest']['nativeCodeEntries']),
                      'proxyModulesExamined': len(report['neoRequiredProxyDispatch']),
                      'existingXboxEvidence': report.get('existingXboxEvidence')}, indent=2))
