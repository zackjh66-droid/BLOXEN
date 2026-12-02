param([string]$RootsPath)
$ErrorActionPreference='Stop';$expected=Get-Content $RootsPath -Raw|ConvertFrom-Json;$deadline=[DateTime]::UtcNow.AddMinutes(18)
do{
 $nonce=[Guid]::NewGuid().ToString('N');$uri='https://hollowwake.jihnjohn10.chatgpt.site/client621/package-integrity?version='+$expected.version+'&nonce='+$nonce
 try{$proof=Invoke-RestMethod -Uri $uri -TimeoutSec 20 -MaximumRedirection 0
  if($proof.policy-ne 'hollowwake-package-integrity-v1'-or $proof.nonce-ne $nonce-or $proof.version-ne $expected.version-or $proof.payload_files-ne $expected.payloadFiles-or $proof.metadata.Count-ne 3){throw 'Release proof does not bind this artifact'}
  for($i=0;$i-lt 3;$i++){if($proof.metadata[$i].code-ne $expected.metadata[$i].code-or $proof.metadata[$i].bytes-ne $expected.metadata[$i].bytes-or $proof.metadata[$i].sha256-ne $expected.metadata[$i].sha256){throw 'Registered roots differ from verified signed artifact'}}
  Write-Host 'Verified HTTPS roots for this exact signed package are registered';exit 0
 }catch{if([DateTime]::UtcNow-ge $deadline){throw 'Exact signed package roots not registered; no client test attempted'}}
 Start-Sleep -Seconds 10
}while([DateTime]::UtcNow-lt $deadline)
throw 'Release proof deadline reached'
