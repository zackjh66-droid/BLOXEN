# Remaining original launcher handoff

> Current status (2026-11-30): the historical vendor-bootstrap limitation below
> is no longer the first failure of the authorized Hollowwake route. Run46167994141
> verified the signed package and live account grant, applied the replacement
> policy, ignored vendor close code4 and attempted actual player login. That login
> received HTTP409 permission_document_not_implemented. See
> evidence/verified-launch-policy-46167994141.json. No original lobby/Xbox proof.

Windows run 46162629051 executed the modified original Season 6 client from the
signed 0.6.24.0 app with the complete verified 139-file dataset (26,449,827,840
bytes). Its native entry, engine, D3D window, original loading screen and Frontend
executed. This is Windows evidence; Xbox has not been tested with this candidate.

The actual client consumed Hollowwake application authentication, exact-build
version policy and system title enumeration successfully. The latter changed
from HTTP403 in run46159100043 to HTTP200. The original hotfix manager reported
`UpdateSuccess_NoChange`, and its login state machine reported `Autologin started`.
This does not demonstrate redemption of the linked player's game exchange code.

The first remaining failure is original UAC launcher-environment validation. The
client reports direct launch, requests close with application environment code4,
forces logout and exits with process code0. Its original message selector maps
code4 to `UnsafeEnvironment_BodyMissingLauncher` (selection at RVA0x13d155b,
localization key at RVA0x3d1f2a0). The log emitter is at RVA0x13d15b6. This is an
explicit original shutdown, not evidence of a missing file or an unresolved import.

The preserved archive contains 422 entries, including BE/EAC Windows bootstrap
executables and FortniteLauncher.exe. The latter identifies itself as a custom
third-party managed launcher containing an SSL-pinning bypass. Its batch script
also disables checks. These files were inspected statically, never executed or
incorporated into the launch path. The archived custom launcher is not an official
supported bootstrap we can claim to reuse.

The missing integration is a supported launcher/bootstrap handoff satisfying the
original UAC checks within the in-process Xbox route. No compatible implementation
or authorized source/specification for that handoff has been established from the
available inputs. Do not counterfeit another launcher's identity, disable the
launcher/PAK checks, or mark them successful to claim a lobby. The available
Windows BE/EAC executable files alone do not establish an Xbox-compatible handoff.

No authenticated lobby, shop connection, original Xbox loading screen or Xbox
controller behavior has been demonstrated. Matchmaking remains disabled. Keep the
working companion and rollback releases; do not promote the private signed
candidate as the completed game or request another Xbox test of this known failure.

See launcher-environment-46162629051.json for exact artifact and digest evidence.

## Additional bootstrap admission check

The unchanged original EXE comparison in run46162629051 also reports direct
launch (OriginalSourceLogs/engine.log line901) and a postponed environment close
with code4 (line1351). Thus the reported missing-launcher condition is not unique
to Hollowwake's DLL conversion. That comparison blocked outbound networking and
does not prove original-client account or lobby behavior.

Both archived BE and EAC bootstraps are native IMAGE_FILE_MACHINE_I386 (0x014c),
not AMD64 (0x8664). Calling the existing production prepare.metadata function on
each rejects it with `Dependency is not x64: <filename>`. These were read-only
static checks; no executable or bundled script was run. BE's embedded diagnostics
refer to installation/startup/communication with its Windows service; EAC refers
to an x86 launcher library. Parsing their certificate-directory metadata is not
cryptographic verification of their signatures.

Microsoft documents that Xbox UWP does not support x86 application development,
and an x64 process cannot load x86 DLLs. Merely converting these EXEs to DLLs or
adding them to the MSIX does not provide a compatible bootstrap. This rules out
reuse of those supplied bootstraps unchanged in the current x64 in-process route;
it does not prove every possible alternative handoff impossible. The handoff
protocol itself remains unimplemented. A supported compatible bootstrap or
authorized source/specification remains the minimum input for completing that
integration without disabling or pretending to pass the original checks.

Sources:
- https://learn.microsoft.com/en-us/windows/uwp/xbox-apps/frequently-asked-questions
- https://learn.microsoft.com/en-us/windows/win32/winprog64/process-interoperability

See evidence/bootstrap-admission-2026-11-28.json for exact production admission
errors and bootstrap hashes. No runtime/game fix or new release is claimed here.
