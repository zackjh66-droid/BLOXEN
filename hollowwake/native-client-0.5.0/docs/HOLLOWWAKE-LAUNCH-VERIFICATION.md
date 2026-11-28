# Experimental 0.6.25 launcher trust policy

The user authorized replacing the original vendor-specific launcher requirement
with real Hollowwake launch verification. This is a changed client trust policy,
not unchanged Epic/BattlEye launch validation. No vendor bootstrap, bypass launcher,
script, fake parent process or pretend BattlEye launch flag is used.

The actual Launch action supplies the linked game account and one-use game code
to HWConfigureHollowwakeLogin. HWAttemptPackagedClient requires the OS-registered
x64 package identity/publisher/family, a recognized signed-package SignatureKind,
a healthy Package.Status, and a successful VerifyContentIntegrityAsync operation.
It retains the existing exact private client/dependency hashes and data checks.
The native host then verifies the fresh unused account exchange grant with the
fixed Hollowwake HTTPS endpoint, default platform TLS certificate verification,
redirects/cookies disabled, bounded timeout, and matching account/build/package/
fresh random nonce/expiry. This is a TLS-authenticated server reply, not an
independently signed receipt or server proof of the remote package signature.
Package signature and content checks occur locally through the OS package APIs.
The game code remains unused so the original game must perform real player login.

Engine.ini initially rearms the vendor launcher check. Only successful native
package/code/account verification permits writing [UAC-FE] bAllowLauncherCheck=False
before the actual client is loaded. That is the explicit vendor-policy replacement;
it is not a claim that the original vendor launcher accepted Hollowwake. Both
bAllowPakCheck and bCloseOnPakCheck are True. Other environment codes, original
PAK/code checks, TLS and game authentication retain their actual failure behavior.
The original code's GEngineIni global (RVA0x556c890) is shared by the UAC-FE reader
and LoadGlobalIniFile("Engine") at RVA0x175f987. No game check instructions are patched.
The launcher policy is restored if native loading returns and is rearmed at the
start of the next real attempt. Failure to verify blocks entry, never grants success.

Backend fixtures test unused/used/expired/revoked/mismatched grants and prove the
verification request does not consume the game login. Native fixture checks cover
account binding, single consumption and rearming/idempotent configuration. These
do not certify actual client, Xbox, loading screen or lobby execution. The signed
integrated Windows run is required; a physical Xbox test remains separate.
