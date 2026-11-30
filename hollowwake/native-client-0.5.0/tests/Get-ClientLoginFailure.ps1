function Get-ClientLoginFailure([string]$Text){
 # Interpret bounded fields from the original game's own logs. No headers,
 # credentials, unbounded response bodies or screenshot heuristics are returned.
 $identity=[regex]::Match($Text,'(?m)^[^\r\n]*LogOnlineIdentity:[^\r\n]*(?:Login request failed\.|Client auth request failed\.)[^\r\n]*')
 $abort=[regex]::Match($Text,'Aborting OnlineAccountCommon login due to error[^\r\n]*')
 if(!$identity.Success-and !$abort.Success){return $null}
 $last=if($identity.Success){$identity.Index+$identity.Length}else{$abort.Index+$abort.Length}
 $prefix=$Text.Substring(0,$last)
 $codes=[regex]::Matches($prefix,'ErrorCode=(errors\.[a-zA-Z0-9_.-]{1,120})(?:,|\s)')
 $statuses=[regex]::Matches($prefix,'Invalid response\.[^\r\n]*\bcode=([1-5][0-9]{2})\s')
 $result=[ordered]@{stage='actual-client-login-flow-failed';firstFailedOperation='original account login state machine';failure='Original client aborted account login; an authenticated lobby was not established.';loginFlowCompleted=$false}
 if($identity.Success){$result.fortniteAuthenticationObserved=$false;$result.stage='actual-client-authentication-failed';$result.firstFailedOperation='POST /account/api/oauth/token'}
 if($identity.Success){
  if($codes.Count){$result.firstAuthErrorCode=$codes[$codes.Count-1].Groups[1].Value}
  if($statuses.Count){$result.firstAuthHttpStatus=[int]$statuses[$statuses.Count-1].Groups[1].Value}
 }else{
  # A successful player login can be followed by a separate access check.
  # Do not mislabel an earlier nonfatal 403 as this later operation's status.
  $result.fortniteAuthenticationObserved=[bool]($prefix-match 'ProcessUserLogin[^\r\n]*Successfully logged in user\.')
  $step=[regex]::Match($abort.Value,'\[CurrentLoginStep=([A-Za-z0-9_]{1,80})\]')
  if($step.Success){$result.failedLoginStep=$step.Groups[1].Value}
  if($step.Success-and $step.Groups[1].Value-eq 'CheckPlatformPlayAllowed'){
   $result.firstFailedOperation='POST /fortnite/api/game/v2/tryPlayOnPlatform/account/{accountId}?platform=PC'
   $http=[regex]::Matches($prefix,'LogHttp:[^\r\n]*/fortnite/api/game/v2/tryPlayOnPlatform/account/[a-f0-9]{32}\?platform=PC, HTTP code: ([1-5][0-9]{2})(?:,|\s)')
   if($http.Count){$result.firstFailedHttpStatus=[int]$http[$http.Count-1].Groups[1].Value}
  }
  if($step.Success-and $step.Groups[1].Value-eq 'CheckServiceAvailability'){
   $result.firstFailedOperation='GET /lightswitch/api/service/bulk/status?serviceId=Fortnite'
   $hostFailure=[regex]::Matches($prefix,'Could not resolve host: (lightswitch-public-service-[a-z0-9-]+\.(?:ol|ak)\.epicgames\.com)')
   if($hostFailure.Count){$result.firstFailedServiceHost=$hostFailure[0].Groups[1].Value;$result.firstFailedTransport='DNS resolution rejected or failed; no HTTP response observed'}
   $http=[regex]::Matches($prefix,'LogHttp:[^\r\n]*/lightswitch/api/service/bulk/status[^\r\n]*, HTTP code: ([1-5][0-9]{2})(?:,|\s)')
   if($http.Count){$result.firstFailedHttpStatus=[int]$http[$http.Count-1].Groups[1].Value}
  }
  if($step.Success-and $step.Groups[1].Value-eq 'QueryKeychain'){
   $result.firstFailedOperation='GET /fortnite/api/storefront/v2/keychain?numKeysDownloaded=0&rvn=1'
   $http=[regex]::Matches($prefix,'LogHttp:[^\r\n]*/fortnite/api/storefront/v2/keychain[^\r\n]*, HTTP code: ([1-5][0-9]{2})(?:,|\s)')
   if($http.Count){$result.firstFailedHttpStatus=[int]$http[$http.Count-1].Groups[1].Value}
  }
  $detail=[regex]::Match($abort.Value,'\[DetailedError=([A-Za-z0-9_.-]{1,120})\]')
  if($detail.Success){$result.firstServiceErrorCode=$detail.Groups[1].Value}
 }
 return $result
}
