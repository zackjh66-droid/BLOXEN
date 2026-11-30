$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Get-ClientLoginFailure.ps1')
# Sanitized, bounded event shapes from actual Windows run46167994141.
$recorded=@'
LogOnline: Warning: OSS: Invalid response. CorrId=omitted code=409 error=Failure ErrorCode=errors.hollowwake.permission_document_not_implemented, Message=omitted
LogOnlineIdentity: Warning: OSS: Login request failed. errormessage=omitted errorcode=409
LogOnlineAccount: Warning: [UOnlineAccountCommon::AbortLoggingIn] Aborting OnlineAccountCommon login due to error [CurrentLoginStep=LoggingIn]
'@
$actual=Get-ClientLoginFailure $recorded
if(!$actual-or $actual.stage-ne 'actual-client-authentication-failed'-or $actual.firstAuthHttpStatus-ne 409-or $actual.firstAuthErrorCode-ne 'errors.hollowwake.permission_document_not_implemented'-or $actual.firstFailedOperation-ne 'POST /account/api/oauth/token'){throw 'Real user-login failure was not classified'}
$unrelated="LogInit: Error: Ignored close request: app environment code 4`nLogHttp: Warning: timeout`nLogFortUI: Autologin started"
if(Get-ClientLoginFailure $unrelated){throw 'Unrelated warnings must not fabricate an account failure'}
$flow=Get-ClientLoginFailure 'Aborting OnlineAccountCommon login due to error [CurrentLoginStep=CheckingEntitlements]'
if(!$flow-or $flow.stage-ne 'actual-client-login-flow-failed'){throw 'Later account-flow failure was ignored'}
Write-Host 'PASS recorded native login failure and nonfatal-warning classification; no lobby claim'

# Actual next operation from run46486662419: account redemption succeeded;
# an earlier optional 403 is not the later platform request's 501.
$platform=@'
LogOnline: Warning: OSS: Invalid response. CorrId=omitted code=403 error=Failure ErrorCode=errors.hollowwake.account_scope_mismatch, Message=omitted
LogOnlineAccount: [UOnlineAccountCommon::ProcessUserLogin] Successfully logged in user. UserId=[omitted]
LogHttp: Warning: request has been successfully processed. URL: https://hollowwake.jihnjohn10.chatgpt.site/fortnite/api/game/v2/tryPlayOnPlatform/account/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa?platform=PC, HTTP code: 501, content length: 186
LogOnlineAccount: Warning: [UOnlineAccountCommon::AbortLoggingIn] Aborting OnlineAccountCommon login due to error [CurrentLoginStep=CheckPlatformPlayAllowed] [LoginResult=26] [DetailedError=service_not_implemented]
'@
$next=Get-ClientLoginFailure $platform
if(!$next.fortniteAuthenticationObserved-or $next.firstFailedHttpStatus-ne 501-or $next.failedLoginStep-ne 'CheckPlatformPlayAllowed'-or $next.Contains('firstAuthHttpStatus')-or $next.firstServiceErrorCode-ne 'service_not_implemented'){throw 'Post-authentication platform failure was misclassified'}
Write-Host 'PASS real post-authentication failure classification, no unrelated status reuse'

$availability=@'
LogOnlineAccount: [UOnlineAccountCommon::ProcessUserLogin] Successfully logged in user. UserId=[omitted]
LogHttp: Warning: libcurl info message cache 0 (Could not resolve host: lightswitch-public-service-prod06.ol.epicgames.com)
LogOnlineAccount: Warning: [UOnlineAccountCommon::AbortLoggingIn] Aborting OnlineAccountCommon login due to error [CurrentLoginStep=CheckServiceAvailability] [DetailedError=Service status request failed for service Fortnite with error: Connection to the server failed.]
'@
$next=Get-ClientLoginFailure $availability
if(!$next.fortniteAuthenticationObserved-or $next.failedLoginStep-ne 'CheckServiceAvailability'-or $next.firstFailedServiceHost-ne 'lightswitch-public-service-prod06.ol.epicgames.com'-or $next.Contains('firstAuthHttpStatus')-or $next.Contains('firstFailedHttpStatus')){throw 'Observed service DNS failure was misclassified or given an invented HTTP status'}
Write-Host 'PASS original service-availability failure classification without fabricated HTTP response'

. (Join-Path $PSScriptRoot 'Protect-GameLogSecrets.ps1')
$fixtureKey=[Convert]::ToBase64String([byte[]](1..32));$fixtureWire=('a'*32)+':'+$fixtureKey
$protected=Protect-GameLogSecrets ('keychain=["'+$fixtureWire+'"] hw621_'+('b'*43))
if($protected.Contains($fixtureKey)-or !$protected.Contains('[KEY_REDACTED]')-or $protected.Contains('hw621_')){throw 'Sensitive original keychain/session wire data was not redacted'}
$keychain=@'
LogOnlineAccount: [UOnlineAccountCommon::ProcessUserLogin] Successfully logged in user. UserId=[omitted]
LogHttp: Warning: request has been successfully processed. URL: https://hollowwake.jihnjohn10.chatgpt.site/fortnite/api/storefront/v2/keychain?numKeysDownloaded=0&rvn=1, HTTP code: 501, content length: 186
LogOnlineAccount: Warning: [UOnlineAccountCommon::AbortLoggingIn] Aborting OnlineAccountCommon login due to error [CurrentLoginStep=QueryKeychain]
'@
$next=Get-ClientLoginFailure $keychain
if(!$next.fortniteAuthenticationObserved-or $next.firstFailedHttpStatus-ne 501-or $next.failedLoginStep-ne 'QueryKeychain'-or $next.Contains('firstAuthHttpStatus')){throw 'Original keychain-stage failure was misclassified'}
Write-Host 'PASS original keychain failure and sensitive keychain-log redaction'

. (Join-Path $PSScriptRoot 'Get-ClientFirstRunAction.ps1')
$firstRun=@'
LogFortUI: [UFortUIStateWidget_Login::EndMOTDFlow] Logged in
LogCommonInput: Verbose: StartNextOperation: activatable panel pushed on stack for panel: ConfirmationWindow_C_2147482172
'@
$action=Get-ClientFirstRunAction $firstRun @{}
if(!$action-or $action.id-ne 'decline-automatic-settings'){throw 'Recorded original first-run dialog was not actionable'}
if(Get-ClientFirstRunAction $firstRun @{'decline-automatic-settings'=$true}){throw 'First-run dialog input must not repeat'}
if(Get-ClientFirstRunAction ($firstRun+"`n"+$recorded) @{}){throw 'A failed account login must not be dismissed by input automation'}
if(Get-ClientFirstRunAction 'ConfirmationWindow_C_1' @{}){throw 'An unidentified dialog must not trigger input'}
$mode=$firstRun+"`nSetUIState] states from: Login to GameModeSelect"
$action=Get-ClientFirstRunAction $mode @{'decline-automatic-settings'=$true}
if(!$action-or $action.id-ne 'select-battle-royale'){throw 'Original mode selection was not actionable'}
if(Get-ClientFirstRunAction ($mode+"`nSetUIState] states from: GameModeSelect to Lobby") @{'decline-automatic-settings'=$true}){throw 'Automation must not click Play in the lobby'}
Write-Host 'PASS bounded first-run ordinary Windows input plan; no inferred lobby or Xbox result'
