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
 if($codes.Count){$result.firstAuthErrorCode=$codes[$codes.Count-1].Groups[1].Value}
 if($statuses.Count){$result.firstAuthHttpStatus=[int]$statuses[$statuses.Count-1].Groups[1].Value}
 return $result
}
