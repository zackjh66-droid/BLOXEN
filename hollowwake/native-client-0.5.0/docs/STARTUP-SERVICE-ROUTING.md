# Startup HTTP service routing in 0.6.26

Windows run 46486662419 reached the original client entry point, initialized
D3D/the Frontend map, redeemed the real linked-account exchange (HTTP 200), and
logged `ProcessUserLogin: Successfully logged in user`. It then aborted at
`CheckPlatformPlayAllowed` because the private platform check returned HTTP 501.
The 403 external-auth lookup and kill-other-sessions failures were also recorded.
Backend version 57 implements those three operations with real account scope,
provider records and access/refresh session-family tracking. Its 30 focused
checks and live normal signup/link/account-init probe pass. Native consumption
is being tested independently; this does not establish an authenticated lobby.

That same game log shows friends reads still targeting vendor service hosts.
The native network policy rejects them. The base MCP override does not replace
per-service configuration. The updated merge includes the startup HTTP service
classes, using their actual names from the original 6.21 image, across all four
AppName/environment configuration passes. It replaces only Protocol, Domain and
AltDomains. It preserves account authentication, TLS, unrelated settings and
all existing launch/data/package checks. Commerce, matchmaking, XMPP and STOMP
configuration is not changed; routing HTTP does not implement those protocols.

Static references in the preserved private client include constructors:
OnlineGameAccessMcp 0x47bb98 (shared base constructor 0x4778c0),
OnlineEulaServiceMcp 0x47aee8, OnlineFriendsMcp 0x506115,
OnlineTitleFileMcp 0x5ac7e7, OnlineUserCloudMcp 0x607c79 and
OnlineBuildInfoMcpV2 0x4793d8. The shared MCP reader at 0x624400 reads
Protocol/Domain/AltDomains; section passes are appended at 0x623ce0.
These static observations support the configuration change, not game or Xbox
execution claims. The existing signed-package/account trust policy remains the
one introduced in 0.6.25; no additional check is disabled.

The separate experimental candidate version is 0.6.26.0. The working companion
and rollback remain unchanged. Physical Xbox execution, input and lobby behavior
remain unverified.

Backend versions 58/59 additionally serve the original availability and feature
list formats. Availability checks a real authorized linked session and readable
title storage; its message identifies Hollowwake's experimental private service.
The feature list exposes only the implemented read-catalog store UI. It grants
no purchases, gifting or matchmaking. The 31 focused checks pass, and version58
also passed a normal live linked-account HTTP probe. Those probes are distinct
from the pending original-client consumption test.

Windows retest 46492848194 actually consumed the version57 repairs: platform
access and external identities returned 200; session cleanup returned 204.
The original game then reached CheckServiceAvailability and aborted after the
network bridge rejected lightswitch-public-service-prod06.ol.epicgames.com
and its ak alternate. No HTTP status was received for that operation. This is
the concrete first blocker addressed by the startup per-service route change.
Original entry/engine/Frontend and linked-account login ran; lobby did not.

Windows run 46497362227 actually consumed the 0.6.26 service routing. Private
availability returned 200 and the original state machine advanced through
CheckEntitledToPlay, DownloadingClientSettings and QueryProfile. The real own
settings enumeration and profile query returned 200. The next abort was
QueryKeychain: GET /fortnite/api/storefront/v2/keychain?numKeysDownloaded=0&rvn=1
returned 501. Friends queries returned 404 and were nonfatal in that run.

The original keychain helper at 0x962570 requires a JSON array with at least one
nonempty string; an empty array is not a working fix. Callback 0x11852ab splits
GUID:Base64 and requires exactly 32 decoded key bytes. The supplied archive has
only six Fortnite base PAKs; all six mounted with the embedded default zero-GUID
key before login. Its actual 32 bytes were verified against eight compiled
DWORD stores: the first four at 0x6089b7b chain to the final four at 0x5e48e73.
The approved build registry uses that genuine key privately; no key bytes are
published here. Missing/wrong-build/wrong-fingerprint registries remain failures.
Client PAK checks remain enabled. The real keychain response still requires an
original-client execution test before any lobby claim.
