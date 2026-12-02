# Observed dynamic USER32 lookup correction

The actual 0.6.29 Windows game log contains `NATIVE_DYNAMIC_IMPORT_MISSING hwu32.dll!SetProcessDPIAware Win32=127`. The original Season 6 lobby was nevertheless visible on Windows; this event is not established as the Xbox stopping operation.

The generated USER32 compatibility DLL contains the static import inventory. The client also queries the physical compatibility handle dynamically for SetProcessDPIAware. The namespace previously asked only that DLL's export table, so the already-supported logical USER32 provider could not receive this additional request.

The correction records signed proxy-source registrations and permits this exact observed late-bound DPI request to reach the configured USER32 adapter. The native provider returns the actual System32 USER32 export only when available. Its result and behavior remain the OS result. No additional fake export, success constant, arbitrary host loader, unregistered-module fallback or new mandatory import is introduced. Missing optional lookups still return null and ERROR_PROC_NOT_FOUND and remain logged.

The owned Windows namespace test checks both logical and physical names, exact OS pointer identity, unregistered handles, nonexistent names and preservation after an unrelated audio-proxy registration. It compares the three other observed optional kernel probes directly against actual Windows exports rather than inventing APIs ending in W. The existing owned UWP window probe additionally requires exact native DPI export delegation.

The original static inventories remain unchanged (843 redirected; 838 platform; additional 1; original dynamic PSAPI 5). An optional DPI query is not silently inserted into these denominators. Console results for this source change are unverified. No new game release is implied by its focused owned-code test.

The latest confirmed Xbox 0.6.28 refusal remains the package verification gate before actual game entry. No Xbox 0.6.29 report was present when checked. The live 0.6.29 signed client, companion, accounts, backend, admin controls, game data and rollback are preserved. Matchmaking stays disabled.
