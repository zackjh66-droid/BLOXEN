# Solo island implementation status

The preserved signed 0.6.26 release remains unchanged. The separate 0.6.28 candidate adds an opt-in Solo Island launch action. This is an execution experiment, not a verified playable Playground release. Matchmaking and external listeners remain disabled.

## Confirmed previous failure

Run 46599637751 reached the original game entry, engine initialization, Athena terrain Browse/LoadMap and Athena_GameMode_C, then failed original local-player Login/spawn with client_missing_unique_id. Startup configuration was restored. No map-load completion, pawn or gameplay was established.

## Integrated change

The new action retains the existing linked-account exchange grant, signed-package proof, content hashes, native import preflight, initialization, native TLS, graphics/input bridge and original game login. Only the explicit solo route binds the verified main image's PeekMessageW import and measured compiler copy. The wrapper forwards the real call and preserves its result and LastError. It schedules one fixed local map travel only on the observed original entry thread after fresh current-attempt game login and FrontEnd log events. These log events are timing signals and confer no authentication.

Before dispatch, the adapter validates exact RIP references, bounded object/name tables, the unique original Kismet CDO and ExecuteConsoleCommand function, Native/Static flags, parameter count/size/property offsets, current Frontend world, executable original ProcessEvent code and its unique Kismet vtable entry. Mismatches block travel with an exact native-launch.log record. It requests original Athena_Terrain and Athena_GameMode_C with no listen option. Original identity and spawn checks are unchanged.

Static facts derive from the inspected exact 6.21 image (analysis SHA256 23109bb8e9a90327db6e858661a6114f00a5af13f254df4b0dd548590a10ddef), its instruction references and unwind table. Runtime must revalidate; this analysis hash is not the preserved 0.6.26 MSIX or a new prepared-image hash. No third-party runtime or reference project code is included.

## Validation required

Engine621ReflectionTest exercises owned synthetic memory, invalid/ambiguous metadata, cyclic properties, invalid reads and fresh login/logout/failure sequencing. Passing it does not run Fortnite. The integrated Windows test must invoke SoloPlaygroundButton, collect original startup/game/crash logs and real screenshots, and distinguish login, travel request, completed terrain load and actual spawned/moving player. The requested Playground playlist/rules and usable solo gameplay remain unverified until demonstrated. Xbox requires physical testing afterward.

Accessible records remain LocalState/native-launch.log, managed-launch.log, launcher-startup.log and GameClean/6.21/FortniteGame/Saved/Logs/FortniteGame.log, with the existing failure upload. No credential, private game payload or raw dump belongs in public evidence.

## First integrated result

Run 46689245477 (source 6c9f454f3778ef71f72b7460ddbdb50b3b454391) compiled and signed the private game-containing 0.6.27 candidate. The actual original game entry ran, initialized the engine, loaded Frontend, completed login and switched to FrontEnd. The solo adapter then refused travel with `name zero is not None`; no terrain request or player spawn occurred. The original game stayed alive.

Static inspection confirmed that FNameEntry stores encoded names. The adapter must use the exact original FNameEntry ANSI/wide copy methods (0x10cb830 / 0x10ccb30), retaining their original current-process decoding behavior. Version 0.6.28 validates and calls those methods on the original game thread, rather than interpreting encoded bytes as text. No cipher, key, seed or reference-project implementation is added. The next integrated execution must validate that correction and continue to the next genuine blocker.

The separate physical Xbox 0.6.26 report has 22 missing delayed, non-main Bluetooth/NDF bindings and no fatal exception. It confirms all139 data files installed and verified; the last actual capability warning is IMM32.dll!ImmCreateContext. It does not establish the exit cause. App type is already Game per the user. Do not mislabel audit-appended capability records as actual game calls, or the last warning as a proven fatal error.
