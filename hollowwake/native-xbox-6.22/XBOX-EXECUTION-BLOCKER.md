# Xbox execution blocker observed in 0.6.36

The physical Xbox attempt reached the OS launch request. It did not reach the
original client entry point. Preserve the installed data, companion, signed
releases and compatibility work. Do not issue a package-only change as a game fix.

## Measured comparison

| Check | 0.6.35 | 0.6.36 |
| --- | ---: | ---: |
| Same original three-image bindings audited | 1203 | 1203 |
| Original bindings failed in launcher AppContainer | 42 | 40 |
| Main-image bindings failed in launcher AppContainer | 40 | 38 |
| Additional provider bindings audited | 591 | 592 |
| Additional provider failures | 0 | 0 |
| Verified asset files | 73 | 73 |
| Verified installed asset bytes | 13602202730 | 13602202730 |

The additional inventory changed by one because the new production adapter has
an additional real platform dependency. It is not part of the unchanged 1203
original-binding comparison. SetThreadName and GetConsoleType are absent from
the new failure list; the two original-ABI implementations resolved on Xbox.

Stages 31, 32, 33, 61 and 71 were recorded. Account-grant validation,
configuration writing, command-file writing and own-package app lookup
completed. AppListEntry.LaunchAsync returned false. No acceptance stage 80 or
native file-bridge use was recorded. The displayed 0x80131620 is the HRESULT
of our IOException after that false result, not an OS-supplied explanation.
Do not attribute it to a filesystem failure or a Fortnite crash.

## Runtime boundary

The preserved original manifest declares mx:OSName=era,
mx:ApplicationEnvironment=title, and Fortnite.app. It is an XDK/ERA native title.
The Hollowwake manifest registers an ordinary Windows.Universal UWP application;
copying the original entry-point string and executable does not implement the
ERA title environment. The import rewrites preserve the executable/TLS bytes.
They are binary compatibility work, not a completed UWP platform port.

Microsoft's console testing documentation states: "You will not be able to test
XDK games on a retail Xbox console." It distinguishes UWP retail Dev Mode from
Xbox Development Kits. Microsoft's GDK documentation likewise distinguishes the
XDK ERA app model, UWP, and Xbox-specific graphics extensions.

Sources:
- https://github.com/MicrosoftDocs/xbox-live-docs/blob/docs/xbox-live-docs-pr/test-release/live-testing-on-console.md
- https://github.com/microsoft/GDK/blob/Main/README.MD

The false launch result itself supplies no extended OS status, so it is not
proof of which internal loader check rejected this attempt. The manifest and
published platform contract establish an unmet runtime requirement independently.

## Minimum missing requirement

For the chosen native-title route: an authorized XDK title deployment/runtime
environment and access to its required providers. A retail Dev Mode UWP package
is not that environment. Alternatively, a real UWP-compatible game platform port
must implement the required activation, physical/GPU memory, graphics, texture,
audio and input behavior. Neither a PAK download nor launcher metadata supplies
that port. The workspace has no completed implementation of those requirements.
Do not fabricate allocations, return dummy success, impersonate retail title
identity, or remove the baseline checks to conceal them.

## Exact remaining launcher-context failures

These are host observations, not native title-process measurements:

| Binding | Win32 error | Main image |
| --- | ---: | --- |
| HWKX622.dll!XMemFree | 127 | yes |
| HWKX622.dll!XMemAlloc | 127 | yes |
| HWKX622.dll!MapTitlePhysicalPages | 127 | yes |
| HWKX622.dll!FreeTitlePhysicalPages | 127 | yes |
| HWKX622.dll!AllocateTitlePhysicalPages | 127 | yes |
| HWKX622.dll!TitleMemoryStatus | 127 | yes |
| GameChat2.dll!ChatManagerFinishProcessingDataFrames | 126 | yes |
| GameChat2.dll!ChatManagerStartProcessingDataFrames | 126 | yes |
| GameChat2.dll!ChatManagerSetAudioEncodingTypeAndBitrate | 126 | yes |
| GameChat2.dll!ChatManagerInitialize | 126 | yes |
| GameChat2.dll!GameChatFailFastWithInform | 126 | yes |
| GameChat2.dll!ChatManagerSetMemFunctions | 126 | yes |
| GameChat2.dll!ChatManagerCleanup | 126 | yes |
| GameChat2.dll!ChatManagerAddRemoteUser | 126 | yes |
| GameChat2.dll!ChatManagerRemoveUser | 126 | yes |
| GameChat2.dll!ChatManagerProcessIncomingPacket | 126 | yes |
| GameChat2.dll!ChatUserGetIsLocal | 126 | yes |
| GameChat2.dll!ChatManagerAddLocalUser | 126 | yes |
| GameChat2.dll!ChatUserSetMicrophoneMuted | 126 | yes |
| GameChat2.dll!ChatUserGetRemoteUserMuted | 126 | yes |
| GameChat2.dll!ChatUserSetRemoteUserMuted | 126 | yes |
| AcpHal.dll!AcpHalCreate | 126 | yes |
| AcpHal.dll!ApuAlloc | 126 | yes |
| AcpHal.dll!AcpHalAllocateShapeContexts | 126 | yes |
| AcpHal.dll!ApuFree | 126 | yes |
| AcpHal.dll!AcpHalReleaseShapeContexts | 126 | yes |
| xg_x.dll!XGComputeOptimalTileMode | 126 | yes |
| xg_x.dll!XGCreateTextureComputer | 126 | yes |
| xg_x.dll!XGComputeTexture2DLayout | 126 | yes |
| d3d12_x.dll!D3D12SerializeVersionedRootSignature | 126 | yes |
| d3d12_x.dll!D3D12CreateDevice | 126 | yes |
| d3d12_x.dll!DXGIXSetFrameNotification | 126 | yes |
| d3d12_x.dll!DXGIXGetFrameStatistics | 126 | yes |
| d3d12_x.dll!D3D12XboxSetProcessDebugFlags | 126 | yes |
| d3d12_x.dll!D3D12XboxCreateDevice | 126 | yes |
| d3d12_x.dll!D3DMapEsramMemory | 126 | yes |
| d3d12_x.dll!DXGIXPresentArray | 126 | yes |
| d3d12_x.dll!D3D12SerializeRootSignature | 126 | yes |
| HWKX622.dll!XMemFree | 127 | no |
| HWKX622.dll!XMemAlloc | 127 | no |

## Scope correction: existing converted Windows route

This document concerns the original Xbox 6.22 XDK/ERA route only. The user’s
0.6.31 Xbox log shows the independent converted Windows 6.21 client executing
engine initialization and creating a D3D11 device on Series S before an exact
object-registration fatal. That supported route already has substantial platform
implementation and does not require launching the original ERA image. A blanket
claim that all routes are blocked or require Fortnite source is not supported.
See ../neo-route-comparison/CLIENT-ROUTE-2026-12-04.md for the fresh actual-game
comparison, retained implementation and exact next errors.
