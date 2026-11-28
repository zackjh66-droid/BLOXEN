# Hollowwake continuation — 28 November 2026

The original Season 6 build is preserved and available in the documented private
archive store. It was downloaded in full and its recorded SHA-256 and all 139
selected data-file hashes passed in actual Windows runs. Do not request another
upload or silently change the build.

Actual client source ece1cccc8cc30f16d41bef660381fa055532bfe7 / run 46093663042 /
private signed 0.6.22.0 passed the former integrity-transfer crash. The real entry,
engine initialization, Frontend load and subsequent original-game ticks were
observed. The client stayed alive. This is not authenticated lobby success.

The first remaining failure is the original libcurl OAuth request to
account-public-service-prod03.ol.epicgames.com and
account-public-service-prod.ak.epicgames.com. The project-only socket policy
rejects those original authorities (libcurl error 6). The game logs explicitly
report authentication failure and No Autologin. Do not describe accounts or lobby
as working. Screenshots currently show the launcher in front of the real game
window; do not present them as visible original lobby screenshots.

Source 62a774f15f66c3446d683b5a88eb336e0d6a3d4e prepares 0.6.23.0 with bounded
ASCII/UTF-16 complete-HTTPS-URL handling, intact paths/TLS, the prior 27-literal
inventory, and explicit checks for the observed failed origins. Seven owned PE
fixture tests and Windows observer syntax passed. The source fails closed if
those origins instead come from PAK/config data; real private inventory and
integrated login have not yet been tested. The observer now raises only its own
actual game window for captures and classifies explicit client auth errors as
integration failures. It does not claim Xbox presentation verification.

The selected Cloud workspace is marked unavailable. The command tool reports
No usable execution environment, although the provider status separately reports
running/connected. Connected GitHub/Sites tools still work. Code and reports are
committed. A reconnection request is pending; do not ask for a new build upload,
new account, or an unrelated project. Restore execution access to the same
workspace before inspecting the retained client/config files or decrypting the
signed MSIX with its retained recipient key.

The 0.6.22 signed candidate plus dependencies remains recipient encrypted in
artifact 15242953532 of run 46093663042, ZIP SHA-256
850a2b6dbbd99a2be460a9b30844de479ed7d10f81e39eec7f5a953ae7144b5f.
It is not a lobby-working Xbox release. The recipient key was retained at
/workspace/hollowwake-analysis/recipient-private.pem. No private key, read/write
token or plaintext proprietary game was committed. The working website (version
49), backend, owner administration, accounts and rollback releases are preserved.
Matchmaking remains disabled.
