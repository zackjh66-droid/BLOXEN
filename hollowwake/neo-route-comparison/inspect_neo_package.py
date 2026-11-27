"""Static metadata from the exact supplied reference; never run its binaries."""
import argparse
import hashlib
import json
import struct
import zipfile
from pathlib import Path

import pefile

PACKAGE_SHA256 = "9d7ead048380ffd73d15afe1c53bd03c54a4ba186a93856bff652937c2c03ef8"
DIRECTORIES = [pefile.DIRECTORY_ENTRY[name] for name in
               ("IMAGE_DIRECTORY_ENTRY_IMPORT", "IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT", "IMAGE_DIRECTORY_ENTRY_EXPORT")]


def image(data):
    pe = pefile.PE(data=data, fast_load=True)
    pe.parse_data_directories(directories=DIRECTORIES)
    return pe


def imports(pe):
    result = []
    for attribute, delayed in (("DIRECTORY_ENTRY_IMPORT", False), ("DIRECTORY_ENTRY_DELAY_IMPORT", True)):
        for module in getattr(pe, attribute, []):
            for symbol in module.imports:
                result.append({"module": module.dll.decode(), "name": symbol.name.decode() if symbol.name else None,
                               "ordinal": symbol.ordinal if symbol.name is None else None, "delayed": delayed})
    return result


def inspect(package):
    data = Path(package).read_bytes()
    if hashlib.sha256(data).hexdigest() != PACKAGE_SHA256:
        raise ValueError("Reference package SHA-256 differs; refusing substitution")
    with zipfile.ZipFile(package) as archive:
        host_name = "NeoXS/Binaries/Win64/NeoXS.exe"
        game_name = "NeoXS/Binaries/Win64/FortniteClient-Win64-Shipping.dll"
        host_data, game_data = archive.read(host_name), archive.read(game_name)
        host, game = image(host_data), image(game_data)
        start = next(e for e in game.DIRECTORY_ENTRY_EXPORT.symbols if e.name == b"StartFortnite")
        jump = game.get_data(start.address, 5)
        if len(jump) != 5 or jump[0] != 0xE9:
            raise ValueError("Reference export no longer has the inspected relative tail jump")
        target = start.address + 5 + struct.unpack_from("<i", jump, 1)[0]
        worker = host.get_data(0x9F20, 13)
        if worker != bytes.fromhex("4883ec28ffd133c04883c428c3"):
            raise ValueError("Reference worker differs from inspected callback")
        members = {}
        for member in archive.namelist():
            if member.lower().endswith(".dll"):
                members.setdefault(Path(member).name.casefold(), []).append(member)
        missing, present, external = [], [], []
        cache = {}
        for binding in imports(game):
            candidates = members.get(binding["module"].casefold(), [])
            if len(candidates) != 1:
                external.append({**binding, "status": "system export unverified" if not candidates else "ambiguous packaged module"})
                continue
            member = candidates[0]
            if member not in cache:
                pe = image(archive.read(member))
                exports = getattr(pe, "DIRECTORY_ENTRY_EXPORT", None)
                cache[member] = list(exports.symbols) if exports else []
            found = any((e.name and e.name.decode() == binding["name"]) if binding["name"] else
                        e.ordinal == binding["ordinal"] for e in cache[member])
            (present if found else missing).append(binding)
        manifest_bytes = archive.read("CloudDir/K7mQx2VnR8pL4cZtY1sWgH5fUa3NdB.manifest")
        manifest = json.loads(manifest_bytes)
        decode = lambda s: int.from_bytes(bytes(int(s[i:i+3]) for i in range(0, len(s), 3)), "little")
        files = manifest["FileManifestList"]
        return {
            "scope": "Static inspection of pinned reference package; export presence is not behavior validation",
            "packageSha256": PACKAGE_SHA256,
            "host": {"path": host_name, "bytes": len(host_data), "sha256": hashlib.sha256(host_data).hexdigest(),
                     "workerRva": 0x9F20, "workerBehavior": "call function pointer passed as thread parameter; return zero",
                     "stackReserve": host.OPTIONAL_HEADER.SizeOfStackReserve},
            "client": {"path": game_name, "bytes": len(game_data), "sha256": hashlib.sha256(game_data).hexdigest(),
                       "dllEntryRva": game.OPTIONAL_HEADER.AddressOfEntryPoint,
                       "dllEntryHex": game.get_data(game.OPTIONAL_HEADER.AddressOfEntryPoint, 6).hex(),
                       "launchExport": "StartFortnite", "launchExportRva": start.address,
                       "launchTargetRva": target, "packagedExportsPresent": len(present),
                       "missingPackagedExports": missing, "unverifiedSystemImports": external},
            "downloadManifest": {"sha256": hashlib.sha256(manifest_bytes).hexdigest(),
                                 "build": manifest["BuildVersionString"], "expectedFiles": len(files),
                                 "logicalFileBytes": sum(decode(c["Size"]) for f in files for c in f["FileChunkParts"]),
                                 "transferBytes": sum(decode(x) for x in manifest["ChunkFilesizeList"].values()),
                                 "nativeCodeFiles": [f["Filename"] for f in files if f["Filename"].lower().endswith((".dll", ".exe"))]},
            "installedAssetFilesRecovered": False, "referenceExecutedInThisInspection": False,
            "hollowwakeExecuted": False, "xboxTested": False,
        }


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("package", type=Path)
    p.add_argument("output", type=Path)
    a = p.parse_args()
    report = inspect(a.package)
    a.output.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({"packageSha256": report["packageSha256"], "clientSha256": report["client"]["sha256"],
                      "launchTargetRva": report["client"]["launchTargetRva"], "downloadedCodeFiles": report["downloadManifest"]["nativeCodeFiles"],
                      "packagedExportsPresent": report["client"]["packagedExportsPresent"],
                      "missingPackagedExports": len(report["client"]["missingPackagedExports"]),
                      "systemImportsStillUnverified": len(report["client"]["unverifiedSystemImports"])}))
