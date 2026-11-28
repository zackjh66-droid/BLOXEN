# Converted client export handoff

Hollowwake's experimental Launch path now calls the converted client's explicit
export through a real native worker callback. Its client converter emits a
position-independent leaf jump from that export to the unchanged original entry.
These are source changes with passing Windows integration checks. They are not
proof that Fortnite 6.21 reaches its loading screen or lobby.

## Reference inspected

The exact supplied `NeoXS_1.0.6.0_x64.msix` was recovered and its SHA-256 matched
`9d7ead048380ffd73d15afe1c53bd03c54a4ba186a93856bff652937c2c03ef8`.
Its actual bundled client DLL is 123,868,672 bytes, SHA-256
`888cf95913857f6b75b6f7ee570a2a6e59c1b71c83db3b5da40f47a8c3b2223d`.

The Neo host passes `StartFortnite` as a worker parameter. Its callback at RVA
`0x9f20` calls that function. The client has a six-byte leaf DllMain, and its
`StartFortnite` export at RVA `0x7995010` jumps to RVA `0x438aa50`.
The downloaded manifest is 10.40-CL-9380822: 175 asset files, 29,764,433,419
transfer bytes, 64,668,683,793 logical installed bytes, and no EXE/DLL entries.
The native client is supplied by the MSIX, rather than replaced by that manifest.

Static inspection found 1,010 client bindings with matching packaged exports;
30 unmatched packaged exports are delayed Vivox voice bindings. Another 167
system imports remain unverified by the static Linux inspection. Export presence
does not establish implementation behavior or Xbox compatibility. The earlier
downloaded asset files were not retained and are not claimed as recovered here.
The reproducible static report is `neo-package-static-2026-11-27.json`.

## Hollowwake implementation

- The existing UI still calls `HWAttemptPackagedClient`. Its native path retains
  account-ticket, content, signature/hash, dependency and graphics-window checks.
- `Runtime.cpp` now selects `NativeClientHandoff::ExportCallback`. The previous
  direct OS-entry route remains available for controlled comparison.
- The native worker calls the actual client export, retains a real return frame,
  and reports the actual thread result. Failed exit queries cannot become a
  fabricated successful zero exit, including a failed query with no last error.
- The converter keeps the original executable instructions, imports, relocations,
  TLS, unwind information and existing exports. Its appended RX launch thunk is
  outside the export directory and separate from DllMain. Relative-branch bounds
  are checked, and source hashes remain pinned.
- Only the experimental source branch changed. No working companion, website,
  account service, owner administration, matchmaking policy or rollback release
  was deployed or replaced. No placeholder APPX was published as a game build.

## Checks performed

[Windows handoff run 46085364755](https://github.com/zackjh66-droid/BLOXEN/actions/runs/46085364755)
passed the production native runtime compilation and owned-code execution checks:

- Both handoff modes execute a real entry on a separate OS thread with native
  TLS, an exact 1 MiB reserved stack, and no inherited host COM initialization.
- Actual return `621` and explicit `ExitThread(77)` are preserved. Missing exit
  providers, invalid modes/reservations and failed queries are rejected.
- An owned EXE is converted by the production converter, loaded by Windows, and
  invoked through the production export callback and jump thunk. TLS callbacks,
  original exports/forwarders, module identity and unwind registration execute.
- DLL attachment executes the owned original entry zero times; explicit launch
  executes it exactly once. Its recorded return address belongs to the host
  callback, preventing an unnoticed compiler tail-call substitution.
- The real C++/CX Launch integration compiles. `GetExitCodeThread` remains a
  dynamically resolved dependency rather than an eager launcher import.

[Native system regression run 46085168695](https://github.com/zackjh66-droid/BLOXEN/actions/runs/46085168695)
also passed. Nonsecret receipts are retained under
`../startup-investigation/evidence/export-handoff-2026-11-28/` so their retention
does not depend on temporary Actions artifacts. These receipts explicitly mark
Fortnite and Xbox execution false. The full Season 6 redirected and unredirected
import inventories have not been revalidated against this changed client build.

## Preserved input recovery and actual-client test

The earlier public-mirror recovery failure is superseded. The original private
store was located through `hollowwake/blob-delivery/README-LIVE.md`; it is a
separate store from the empty default public Blob store. No archive re-upload or
user-supplied replacement was required. The earlier default-store inspection
was insufficient to conclude that the preserved game was missing.

The existing private archive matches the recorded path and 12,528,679,454-byte
size. Its sealed full-readback marker matches build `6.21-CL-4526925` and original
archive SHA-256 `bae66d8b0ff7e8ebea4361e835579c180bc2a2e618d04808f72b40214ababee5`.
Four current exact byte ranges match their recorded SHA-256 values. The entire
12.5 GB archive was not freshly downloaded and rehashed in this recovery check.

All 130 selected native files, totaling 247,995,528 bytes, were recovered from
the archive prefix and independently matched their pinned file hashes. The
100,729,744-byte main executable matches
`9d18fb5c5c43ddc21251d5ce9e026ca01f90d42921dd741973bd5536e8949478`.
The existing licensed-provider archive was also located at its exact 39,172,799
byte object and pinned hash. No Neo client or third-party launcher was used as
replacement game code.

Actual-client run
[46087211805](https://github.com/zackjh66-droid/BLOXEN/actions/runs/46087211805)
uses source `8d3760d242f17263839f223ca90e30946e5438f7`, the preserved private inputs,
and private experimental version 0.6.21.0. A run-specific recipient-encrypted,
short-lived read lease supplies those inputs without publishing credentials or
proprietary files. This run is separate from the passing owned-code checks.
Its actual entry, engine, graphics, authentication and crash evidence must be
examined before stating whether the changed path improves Fortnite execution.
Xbox execution and an original lobby remain unverified.

## Actual 0.6.21 result and integrity-metadata repair

Run 46087211805 downloaded all 12,528,679,454 archive bytes and freshly matched
its recorded SHA-256. All 139 selected data-file hashes passed, totaling
26,449,827,840 installed bytes. The app independently verified those files and
53 installed code files, linked a normal temporary account, obtained its
short-lived game ticket and invoked the actual Launch action without a debugger.
The actual export callback entered Fortnite, initialized its engine and completed
`/Game/Maps/Frontend`. It then exited with `0xC0000005`. No visible original lobby
or Fortnite-compatible account login was demonstrated. The unchanged original
comparison stayed alive through all 36 observations with the same data.

The first remaining failure was unchanged: the original helper at RVA
`0x6097501` computed module base plus `0x141775ae0`; the comparison values were
`0xb9f4a301` and `0x99f4a301`. The callback correction did not fix this failure.
Against the same Windows inventories, redirected 843, unredirected 838,
additional 1 and dynamic 5 groups each still had zero unresolved bindings.
These are Windows results, not Xbox compatibility claims.

The private converted image was recovered through authenticated recipient-only
decryption. Its original guard includes protected PE-header bytes in its XOR
checksum. The EXE-to-DLL flag change occurs in those bytes. A CPU-only model of
the actual guard reproduced the native `0xb9f4a301` result; a control restoring
only the original EXE flag produced the expected `0x99f4a301`. This control is
an analysis experiment; that flag-hiding change is not implemented in the app.

The 0.6.22 preparation now regenerates the image-integrity **data** for the
explicitly converted DLL. A separate calculator reproduces all 159,394 protected
ranges and 16,592 normalized pointers. It requires the canonical initialized
image's checksum to pass first, verifies the exact source hash and inventories,
and calculates the actual converted checksum. Only the four-byte checksum-data
slot at RVA `0x136417a` is updated; this slot is outside the protected input
ranges. Original guard instructions, comparisons and failure branches remain
unchanged. The DLL flag remains truthful. No API success return is substituted.
The Appx signature and code SHA-256 inventory still cover the complete file.

The final executable-section audit now explicitly reports the checksum-data
change. It no longer claims every executable-section byte is unchanged: it
allows only that independently recalculated data slot and rejects any other
change. Compile-time pins independently repeat the calculation and audit.
The source canonical image and existing working releases remain unchanged.

Six owned arithmetic/relocation/corruption tests passed. In the CPU-only actual-
guard model, regenerated metadata permits the original comparison, while a
one-byte protected-input corruption still reaches the original failure helper.
This model implements no imported API and is not native Windows or Xbox startup
proof. The next signed integrated candidate must pass actual execution before
any loading-screen, login or lobby improvement is claimed.

Nonsecret actual-run and separately labeled model receipts are preserved in
`../startup-investigation/evidence/export-handoff-2026-11-28/`.

The first 0.6.22 job, run 46092688900, passed native preparation and the six
arithmetic tests but rejected compile-time pins before a private package or game
attempt existed. The DXGI instruction audit had been stamped before the checksum
data update, leaving its input/output SHA stale. A local comparison reproduced
that its only differing fields were those two hashes; all original graphics
instructions still matched. The preparation now performs that audit after the
metadata write. Its hash equality check remains required. Pin-writer stderr is
also collected in full before rejecting a nonzero exit, and the nonsecret
integrity/audit receipts are retained when private preparation succeeds.


## Actual 0.6.22 execution: former crash passed, login routing remains

[Run 46093663042](https://github.com/zackjh66-droid/BLOXEN/actions/runs/46093663042)
compiled, signed and verified the integrity-adjusted private client. It freshly
verified the original archive and all 139 data files; the app independently
verified 53 code files, linked its normal test account and invoked Launch.
Fortnite entered its original engine and Frontend map, kept ticking and remained
alive in all 27 observations. The earlier invalid-transfer crash was absent.
The unchanged Windows binding inventories again had zero unresolved entries.

This is not authenticated lobby success. The original game reached its Login
state and attempted POST /account/api/oauth/token against the original Epic
account-service prod03.ol and prod.ak hosts. The project-only socket policy
rejected those hostnames, and libcurl reported error 6. The actual game then
logged Client auth request failed and No Autologin. Frontend_Lobby sublevel
preloading does not establish a logged-in lobby. Desktop screenshots still show
the launcher in front of the separate Fortnite window, so visible game rendering
is not claimed from those captures. Xbox remains untested.

The evidence reader checks the public numeric/log/screenshot artifact's source
commit and ZIP SHA-256. It runs no game or artifact-supplied code and never
reads the separate proprietary encrypted delivery. This allowed review while
the selected local Cloud workspace was unavailable.

The 0.6.23 source candidate extends service literals to ASCII and complete HTTPS
URLs, preserving paths and TLS. It retains the established 27 bare UTF-16
literals and requires both observed failed account origins to be found. If the
origins instead come from PAK/config data, preparation rejects the unsupported
static route explicitly. No DNS alias, TLS bypass, invented login response or
successful-client claim is added. Original integrity checks remain required.

The Windows observer now raises only the actual Fortnite window owned by its
test process before captures, recording real OS results. This is a test capture
change, not a verified Xbox presentation fix. Explicit original-client OAuth
failures are now classified as integration failures even when the engine stays
alive. Private file inventory and actual login testing of this source candidate
remain blocked until the existing Cloud workspace is reconnected. The retained
build must not be uploaded again. Website/backend, accounts, owner controls,
matchmaking policy and working rollback downloads remain unchanged.
