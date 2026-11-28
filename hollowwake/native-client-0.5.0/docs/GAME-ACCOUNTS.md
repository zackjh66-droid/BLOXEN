# Linked accounts — 0.5.7

Launcher linking preserves the existing Hollowwake device session. Immediately before native entry the launcher requests `/api/client-adapter/exchange` with that session, validates the exact build/origin/account ID, then passes only a 300-second single-use game ticket to `HWConfigureClientLogin`. The native launcher constructs the exact build's `AUTH_TYPE=exchangecode` arguments through its guest command-line/WinMain bridge. No project session, password or game refresh token is embedded in the MSIX or passed as an OS process argument.

The prepared private copy replaces bounded account/Fortnite service hostname literals with Hollowwake's HTTPS hostname. The established 27 wide bare-host literals remain mandatory. ASCII and full HTTPS URL authorities are also checked, preserving their paths. SHA-256 input pinning, non-executable section checks, unchanged image size and a recomputed explicit runtime pin are enforced. Both `/client621/...` and native root `/account/api/...`, `/fortnite/api/...` route to the existing adapter.

Actual Windows run 46093663042 entered Fortnite's original engine and sign-in widget, but OAuth still requested the original account hosts. The alternate `account-public-service-prod.ak.epicgames.com` is absent from the preserved readable image's static inventory. Static replacement alone therefore does not cover the actual failure.

The 0.6.24 source adds explicit native MCP configuration routing before entry. The actual client's reader at RVA 0x624400 reads `Protocol`, `Domain`, and `AltDomains`; its section loader at 0x623ce0 appends space-delimited application/environment suffixes. The actual game log identifies `Saved/Config/WindowsClient/Engine.ini`. The native launch action now requires the own-user Saved mapping, merges the BaseService/AccountService/GameService primary and alternate routes for the Fortnite/Prod scopes into that file, backs up the first original file, and reads back its write before passing the existing one-use game ticket. Unrelated settings remain intact. No password, ticket, or launcher session is written there. Unsupported/unreadable configuration blocks entry.

Private preparation explicitly records `hollowwake-mcp-saved-engine-ini-v1`, retains origins absent from static literals, and does not claim those origins were patched or that the game consumed the configuration. A static-only invocation continues to reject missing observed origins. The prepared-header generator requires this configuration policy. Original guard instructions, authentication checks, CA validation and TLS hostname validation remain active. Original service hosts remain denied by the network bridge, so an ignored override remains a visible failure.

Local production-code merge tests and game-ticket tests pass; the actual game consuming these new settings and authenticating as the linked account still require integrated Windows execution and physical Xbox testing. The backend source-credential operation initially returned an internal tool error, then succeeded on retry. The existing Hollowwake Sites source at 74d59551e438a1b5b93c2f2d30cbcc9806ac88c7 was opened, built, and passed 20 focused account/adapter/admin tests. These are HTTP/database fixtures, not native game login proof. No account adapter or live website change was needed for those passing checks. Existing accounts, website and rollback releases remain intact. Matchmaking remains disabled.

Game account IDs persist in `client621_account` and are bound to the actual linked Hollowwake user. Display names follow that user. Access and rotating refresh credentials are separately scoped and hashed at rest; refresh cannot authorize project/device APIs. Revoking the linked device or suspending the account invalidates game authorization. Logout kills the device's game credentials. Native Basic public-client metadata never provides account authority. Password/client-credentials grants are rejected. The additive client_id migration preserves existing sessions and binds refresh grants to their original public-client identifier.

Existing profile/equipment/catalog adapters share authoritative admin inventory/shop records and reject unvalidated cosmetics. They are protocol implementations tested with owned fixtures; native client interpretation, loading, character rendering, menus and lobby operation are UNTESTED in this build. Presence is not implemented; Sites has no raw-TCP XMPP listener. Matchmaking remains disabled. No official Epic account is created or used.

Game code may write credentials to its own Saved/Logs. Those raw game logs are private and are not included in the structured diagnostic upload. Never publish raw logs or the session vault without redaction. The sanitized startup report excludes arbitrary command lines, tokens, URLs and file contents.


## Actual prelogin progression and current backend

Windows run 46152274107 rendered the original sign-in UI in the modified client,
then received project OAuth HTTP401 `invalid_client_metadata`. Sites version50
corrected HTTP Basic scheme casing. The native source also constructs an
application `client_credentials` handshake before player login. The existing
Hollowwake backend now has separate hashed, five-minute, revocable application
sessions. These cannot authorize a project account, player account/profile or
catalog. Player authority still requires the one-use linked-device exchange.
Migration0005 was not applied by local archive publication; version51 was held
back and the site rolled back to50. The supported source-build fallback in
version52 applied the migration. Live owned HTTP tests verified grant200, verify200,
private-account denial403, project-session denial401, revoke204, revoked-token401.

Native run46154827651 then passed application authentication (MCP Connected),
but its GET `/fortnite/api/v2/versioncheck/Windows` received HTTP403
`application_grant_not_account_authority`, producing `UpdateFailure_PatchCheck`
and `No Autologin`. The final original UI state was Login. The raw observer
missed this protocol failure and reported engine-only success; the corrected
observer now rejects it and retains the exact operation and error code.

Sites version53, source bffdc5fab57f2e3c82729bac32c43139e7a2dafa, adds an
authorized public build-policy read for that exact route. It requires precisely
`++Fortnite+Release-6.21-CL-4526925-Windows`, rejecting missing/duplicate/different
versions. The actual original parser at RVA0x5a205e reads JSON `type` and recognizes
`NO_UPDATE`. This response is project build policy, not an integrity/authentication
check bypass or a claim of Xbox/lobby availability. The application grant remains
denied player data. All22 focused HTTP/D1 checks passed; live owned policy checks
returned supported200, unsupported400, missing400, private-account403 and revoke204.
The next native run must demonstrate consumption of the policy and player login.

The exact Windows dependency inventory remains843 redirected/0 missing,
838 unredirected/0 missing, additionalAPEX1/0 and dynamicPSAPI5/0. These unchanged
inventories and successful Windows operations do not establish Xbox behavior.
No homepage, branding, account, owner-admin or rollback release was replaced.
Matchmaking remains disabled.
