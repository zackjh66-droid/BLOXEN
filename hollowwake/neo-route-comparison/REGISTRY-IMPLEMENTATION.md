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
