function Protect-GameLogSecrets([string]$Text){
 if($null-eq $Text){return ''}
 # Redact keychain wire values before the generic token matcher can split a
 # Base64 key. No real game key is present in this source or its fixtures.
 $Text=$Text-replace '(?i)((?<![A-Za-z0-9])[0-9a-f]{32}:)[A-Za-z0-9+/]{43}=','$1[KEY_REDACTED]'
 $Text=$Text-replace '(?i)(-AUTH_PASSWORD=)[^\s]+','$1[REDACTED]'-replace '(?i)(Bearer\s+)[^\s"<>]+','$1[REDACTED]'-replace '(?i)((?:exchange_code|access_token|refresh_token|session_token)["\s:=]+)[^\s",;&<>]+','$1[REDACTED]'-replace '(?<![A-Za-z0-9_-])[A-Za-z0-9_-]{43}(?![A-Za-z0-9_-])','[REDACTED]'
 return ($Text-replace '(?<![A-Za-z0-9_-])hw621(?:r|c)?_[A-Za-z0-9_-]{43}(?![A-Za-z0-9_-])','[REDACTED]')
}
