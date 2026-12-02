# Native Xbox Season 6.22 candidate

The user selected Xbox **6.22-CL-4538154** on 2026-12-02. This is a separate
candidate in Hollowwake; the published 6.21 package, companion, accounts,
website and rollback downloads are unchanged. Matchmaking remains disabled.

## Verified acquisition

FortForge's Season 6 Xbox page lists 6.00 and 6.22, not 6.21. Its 6.22 dump
download returned HTTP 410. Its 6.00 dump returned HTTP 404 (`NoSuchKey`).
A separate mirror was found through the Xbox archive linked from
`mxtr1xx/Fortnite-Build-Archive`:

https://archive.org/download/fortnite-xbox-one-dumps/Fortnite_1.0.453.8154_neutral__d5xxtpggmzx6p.zip

The complete 13,418,486,878-byte archive was streamed, every member's size and
CRC verified, and SHA-256 calculated. Its SHA-1 matches the mirror's metadata:

* SHA-256: `bd4876e0fc28b724d8c1aea049711ac39ea4a840faf83a46f535ccfc91827825`
* SHA-1: `bc03109b8ac8172a02941cdbeff63cb5b429bc38`
* Game payload under `Mount/`: 105 files, 13,754,595,494 bytes.
* Native executable SHA-256:
  `5f1e458509f3eda496c5d8caa9b963702423e8a86418ca1776f7ee4e84472a80`.

The 8 GB local workspace cannot retain the entire archive or asset set.
Selected native code is retained privately, and a complete per-file SHA-256
manifest is retained privately for subsequent installation work. No game file
or embedded Microsoft OS/runtime dump is committed to this repository.

## Actual dependency inventory

The executable is AMD64 PE32+ (subsystem 2), with 586 normal import bindings.
It is already compiled for Xbox; the Windows 6.21 DLL preparation and its
captured initialization must not be applied to this different executable.

Its providers include `kernelx.dll`, `d3d12_x.dll`, `xg_x.dll`, `AcpHal.dll`
and `GameChat2.dll`. Required operations include `D3D12XboxCreateDevice`,
`DXGIXPresentArray`, `AllocateTitlePhysicalPages`, `MapTitlePhysicalPages`
and `TitleMemoryStatus`. Their availability and behavior in retail-console
Dev Mode have **not** been demonstrated.

`GameChat2.dll` contributes 131 bindings. The registered
`Microsoft.Xbox.Services.dll` contributes 486 bindings and additionally needs
the older `vccorlib110.dll`, `MSVCP110.dll` and `MSVCR110.dll` runtimes. These
are inventory counts, not unresolved-import counts. No Xbox availability
result, compatibility implementation or dummy success is inferred from them.

The original manifest declares the `Fortnite.app` entry point, the Xbox 2013
manifest namespace, extended Xbox system resources, Xbox Live/networking
extensions and Kinect audio/gamechat capabilities. A native Xbox package is
not established as a Dev Mode UWP application merely by changing its name or
container extension. Original title/service identity is not Hollowwake's.

## Current check

`inspect_inputs.py` privately acquires 26 exact native code/manifest/resource
members using bounded HTTP ranges. It verifies sizes, ZIP CRCs and the pinned
per-file SHA-256 hashes, then reports the actual three-image import graph.
`Test-NativeManifest.ps1` runs Windows SDK MakeAppx validation with the original
manifest, without `/nv`, signing, execution or release publication. Its output
package is discarded. It tests metadata compatibility only; game assets are
not staged and runtime compatibility is not tested by that operation.

Use the existing native-client workflow's explicit
`[native-xbox622] [no-private-inputs]` assessment mode. Only dependency metadata
and SDK results are uploaded. The existing 6.21 build job is excluded in that
mode. A passing metadata check is not a functioning game or a reason to
publish another package.

Before release, native activation, the required runtime providers, graphics,
the file-access bridge for separately installed Xbox assets, Hollowwake
account routing and the original loading/lobby must be integrated and tested.
No 6.22 executable has been run, no Xbox lobby is demonstrated and no new
signed game release is claimed by this work.
