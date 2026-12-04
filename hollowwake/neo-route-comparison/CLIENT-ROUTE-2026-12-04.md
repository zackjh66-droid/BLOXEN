# Neo actual-client route and Hollowwake Xbox evidence

## Decision

Continue development on Hollowwake's existing converted **Windows 6.21** client
route, using the preserved private inputs and independent HW compatibility work.
Preserve the Xbox-native 6.22 experiment and all releases as rollback/evidence.
The 6.22 AppListEntry activation refusal does not invalidate the Win64 route.
Do not ask for another 6.22 activation test or publish a package-only update as
an implementation of the converted route.

This comparison does not replace Hollowwake with Neo, copy Neo's DLLs into our
app, switch projects, enable matchmaking or change live download defaults.

## Actual client code inspected

The exact supplied Neo MSIX was freshly SHA-256 verified. Its actual bundled
FortniteClient-Win64-Shipping.dll is 123868672 bytes, SHA-256
888cf95913857f6b75b6f7ee570a2a6e59c1b71c83db3b5da40f47a8c3b2223d.
It identifies as 10.40-CL-9380822. It is a converted Win64 DLL, with a small DLL
attachment entry and explicit StartFortnite launch export into the game.
TLS, relocation and unwind metadata are retained. The game imports ordinary
D3D11/DXGI and UW* Win32 compatibility modules; it is not the Xbox 6.22 ERA image.

The embedded 10.40 download manifest lists 175 asset files and **zero EXE/DLL
entries**. The old downloaded asset directory was not retained. This does not
prevent code inspection: the modified game DLL and its compatibility providers
are already in the preserved signed package. No renewed Neo login or large
asset download is needed to inspect those supplied code files.

Fourteen compatibility modules required by the actual game were inspected.
Their function exports are indirect dispatch slots initialized/resolved at
runtime. ShimResolveAll, ShimSetOverride, ShimUnresolvedCount and
ShimUnresolvedName are present. Static export presence is not an implementation
result. The inspected USER32 resolver also contains a zero-return fallback;
that fallback is not appropriate behavior to reproduce for missing Hollowwake
APIs. Function-slot binding and actual operation semantics must be verified.

The host's override setup contains the desktop window/input API names, while a
separate CoCreateInstance override setup names XAudio2Create and Windows XAudio
providers. These are static relationships, not an observed Neo execution trace.
No proprietary callback implementation was copied or executed.

Hollowwake's preserved 0.6.31 contains the independently converted 6.21 game DLL,
with separate attachment and StartHollowwakeClient export, TLS, relocation and
unwind metadata. Its HW import modules and native worker callback already
implement the same broad host/DLL/content separation. Reuse this work.

## Existing physical Xbox evidence

The user's supplied fortnitegame.log _1_.txt identifies:

- Hollowwake package 0.6.31.0; actual game Release-6.21-CL-4526925.
- Microsoft Xbox Series S CPU and the console LocalState/package layout.
- SraKmd_arden D3D11 adapter, feature level 11_0, selected adapter 0.
- Direct3D device creation, subsequent async texture creation and GPU timing.
- Access denied (5) when persisting MachineId, then RequestExit(0).
- Later fatal: Attempt to process None/Default__Field before it has been added.

This is direct evidence of the converted Windows client executing original
engine initialization and graphics on the user's Xbox. It supersedes any broad
claim that a useful UWP-compatible route cannot exist without Fortnite source.
It does not establish correct final presentation, successful login or a lobby.

The actual 0.6.36 report concerns the other, original Xbox 6.22 executable:
AppListEntry.LaunchAsync returned false. That is a separate failure and must not
be substituted for the 6.21 engine's exact fatal when fixing the converted route.

## Concrete next implementation targets

1. Correct persistent app-local storage for the game's Unreal MachineId path.
   The 6.21 game directly imports RegOpen/Create/Query/Set/Close from ADVAPI32;
   Neo routes its registry imports through UWADVAPI. This difference is measured,
   but it does not establish how Neo handles denied writes. Implement real
   private persistence with valid buffer, type, rights and failure semantics;
   do not return invented success or write to another app's/host registry.
2. Trace the original 6.21 object-registration/async-loading fatal at line 736,
   and validate initialization and teardown ordering. The earlier exit request
   may be relevant; its causal relationship to the fatal is not yet established.
   Do not remove that engine check, force an object into an invalid state or
   pretend changing the stored-value error alone proves a fix.
3. Validate on the actual integrated Win64 route, including unredirected imports,
   private code packaging, content verification and controller/window behavior.
   A new Xbox package requires a concrete relevant implementation change; the
   reference comparison alone is not a new game release.

## Reproduction and evidence

Run inspect_client_route.py with the pinned Neo MSIX, the preserved 0.6.31 MSIX,
and optional --xbox-log pointing to the user's original log. The output contains
only code metadata, required export/dispatch observations and whitelisted log
facts. It never loads a reference DLL, executes a launcher, emits raw command
lines or includes an account grant. client-route-evidence-2026-12-04.json is the
fresh result. Proprietary files and raw log remain private.
