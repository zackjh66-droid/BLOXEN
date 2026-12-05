# Converted 6.21 persistent identifiers

The existing client emits access denied (5) persisting MachineId on Xbox. The
adapter redirects only the exact HKCU Unreal identifiers namespace to the own
UWP application's LocalSettings container. Both verified section spellings
(Unreal Engine/Identifiers and the registry-style backslash form) are accepted.
Actual value bytes and registry type persist; values are never manufactured.
Unrelated registry paths call the real system provider under normal app rights.

The actual converted image's ADVAPI32 import descriptor is relocated to HWADV;
original executable sections remain unchanged. The independent HW compatibility
resolver binds the six supported operations and genuine providers for the rest.
Returned handles track access rights and lifetime. This is a scoped stored-value
implementation, not a general Windows registry replacement. Native enumeration
of virtual handles is not implemented. Values larger than the documented 1024
byte adapter limit fail instead of reporting an unsaved write. No OS machine ID,
Xbox identity or account authentication is forged.

Windows UWP behavior run 47450816844 passed the production implementation in two
separate app processes: actual persistence, type/size queries, case-insensitive
names, buffer overflow handling without overwrite, rights, deletion, quota and
closed-handle failures. The full production native runtime also compiled.
This check ran no Fortnite code and did not use an Xbox.

The candidate is version 0.6.37.0 using the preserved converted Windows 6.21
client, not the rejected native Xbox 6.22 entry. The added HWADV code module
increases the exact expected signed payload count from 76 to 77; release-root
export additionally requires that module. All catalog, signing and integrity
checks remain in place. The signed candidate and original engine attempt must
pass relevant verification before publication. Later Default__Field startup
failure remains a separate test target; its relationship to the earlier exit
request is not yet established.

The preserved actual 0.6.31 converted image also confirms the targeted call sites:
read helpers at RVA 0x17a8290 and 0x17ad8da use RegOpenKeyExW,
RegQueryValueExW (size then data), and RegCloseKey. The stored-value error
helper at RVA 0x17b3e20 uses RegCreateKeyExW, RegSetValueExW, and RegCloseKey.
These are read-only binary observations, recorded in registry-call-sites-621.json;
all six operations are covered by the production adapter. No claim that the
later engine fatal is fixed is inferred from these references.


## Integrated 0.6.38 execution

Source f10cc97b88fec6332f080f359ec96e6555b55d0b, run 47456448982, packages
the modified converted 6.21 game DLL and HWADV.dll. All 77 signed payload files
passed the complete installed AppContainer integrity check. Production registry
behavior run 47456362754 additionally passed two separate UWP processes using
a native game-like worker without COM initialization, including documented
type-only/existence-only queries and genuine failures.

The fresh signed app began with zero selected content files. Its own authenticated
downloader transferred 12,356,022,452 bytes, then verified 139 files totaling
26,449,827,840 bytes. No operator data prestage was used. The real Launch button
created the native worker and executed the original client. Engine initialization,
Frontend map loading, successful project-account login and the applied Athena
profile were recorded. Independent review of the actual after-launch-24 capture
shows the original Season 6 lobby, character and linked test-account display name.

The original automated result is retained unchanged: it requests independent
lobby evidence review and therefore leaves the aggregate workflow red.
WINDOWS-LOBBY-638.json records the completed review against exact screenshot/log
hashes rather than changing that original receipt or treating Frontend preload
as login proof. MachineId, Default__Field, fatal error and RequestExit are absent
from this attempt's game log. Windows is the measured platform; this exact
package still requires physical Xbox testing. Matchmaking remains disabled.
