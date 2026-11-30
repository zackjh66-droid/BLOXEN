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
