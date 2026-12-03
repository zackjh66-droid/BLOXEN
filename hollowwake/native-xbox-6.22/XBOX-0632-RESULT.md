# Xbox 0.6.32: first measured native-route result

The physical console reports for package 0.6.32.0 establish that all 73 data files
passed installation checks: 13,602,202,730 installed bytes, zero missing files.
The `before_entry` report was followed about one second later by a
`launch_return` report with `NATIVE_STARTUP_FAILED HRESULT=0x80131620`.
No accepted native activation or file-bridge use was recorded. The native entry,
original loading screen and lobby were not demonstrated.

`0x80131620` is the managed IOException value used by several explicit launcher
checks. It is not an Xbox loader status, a named missing DLL, or a Fortnite crash
code. The previous dialog omitted this failure entirely. The last pre-entry
checkpoint occurs after account-grant preparation and before native activation;
these observations do not establish consumption of the account grant by Fortnite.

The source now prefers the documented own-package AppDiagnosticInfo activation
operation, preserving AppActivationResult.ExtendedError and requiring a real
AppResourceGroupInfo before recording acceptance. Where this API provides no
matching target, the existing app-list operation remains available. Each launch
action invokes at most one activation operation; a rejected operation is not
retried or treated as success. The boolean-only route explicitly distinguishes
`false` without an OS reason. No native identity, import, signature, integrity or
content checks were removed. The summary now displays the recorded failure.

This is an activation/error-handling change, not proof that the client can run
in Dev Mode. No new signed game release is claimed from its compilation.

The minimum missing evidence is the native OS activation failure, obtainable by
starting the installed Native622 entry from Xbox Device Portal and recording its
returned error, or through the detailed activation result on the console. Direct
launch alone does not establish account handoff: the launcher removes its short
lived command file after a failed managed activation. No additional content
installation is required to obtain the OS launch result. Keep the installed data,
working companion and rollback packages.

References:
- https://learn.microsoft.com/en-us/uwp/api/windows.applicationmodel.core.applistentry.launchasync
- https://learn.microsoft.com/en-us/uwp/api/windows.system.appdiagnosticinfo.requestinfoforpackageasync
- https://learn.microsoft.com/en-us/uwp/api/windows.system.appactivationresult

## Device Portal result: 2026-12-03 16:46

Direct Native622 activation in Xbox Device Portal returned signed decimal
-2144927141, hexadecimal **0x8027025B**. Microsoft defines this as
`E_APPLICATION_ACTIVATION_EXEC_FAILURE`: the app did not start. It is not
`E_APPLICATION_ACTIVATION_TIMED_OUT` (0x8027025A) or the temporary licence error
(0x8027025C). It does not identify the underlying image-loader or initialization
failure. Changing the launch API alone cannot be represented as resolving this.

The final signed manifest and native code member were rechecked. The selected
Native622 entry points to the actual packaged Xbox executable. Original normal
import inventories remain 586 main-client bindings / 1,203 three-image bindings.
Required Xbox provider modules and VC110 dependencies are not thereby proven
available in the Dev Mode native process. Their absence from the main MSIX alone
does not prove they are missing from the OS/framework dependency graph. No
specific runtime import failure can yet be named from this error.

Reference: https://learn.microsoft.com/en-us/windows/win32/com/com-error-codes-4
