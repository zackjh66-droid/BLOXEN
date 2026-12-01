# Reuse the exact already signed/tested release for server-side presentation
# changes. Do not recompile the game or silently substitute another package.
param([Parameter(Mandatory=$true)][string]$OutputDirectory)
$ErrorActionPreference='Stop';$origin='https://hollowwake.jihnjohn10.chatgpt.site'
$root=Join-Path $env:RUNNER_TEMP 'HollowwakeReleased621';New-Item -ItemType Directory -Force $root,$OutputDirectory|Out-Null
Import-Module Microsoft.PowerShell.Utility
$session=[Microsoft.PowerShell.Commands.WebRequestSession]::new();$signedIn=$false
try{
 $name='hw_install_'+[Guid]::NewGuid().ToString('N').Substring(0,10)
 $body=@{email=$name+'@hollowwake.test';username=$name;name=$name;password=([Guid]::NewGuid().ToString('N')+'!A9'+[Guid]::NewGuid().ToString('N'))}|ConvertTo-Json
 $null=Invoke-RestMethod -Method Post -Uri ($origin+'/api/auth/sign-up/email') -WebSession $session -Headers @{Origin=$origin} -ContentType 'application/json' -Body $body -TimeoutSec 30;$signedIn=$true;$body=$null
 $package=Join-Path $root 'Hollowwake_0.6.26.0_x64.msix';$support=Join-Path $root 'support.zip'
 Invoke-WebRequest -Uri ($origin+'/api/downloads/native-626') -WebSession $session -UseBasicParsing -OutFile $package -TimeoutSec 180
 Invoke-WebRequest -Uri ($origin+'/api/downloads/support-626') -UseBasicParsing -OutFile $support -TimeoutSec 180
 $packagePin='b3937b934eef0ce29677ea4d9a12a9e16523ec5a339e92f0bbd73d0cc1a0e370';$supportPin='5fb8ed532e03ad72219302d6a4dd33724a27d80bab251d8383d2ee43b1df01e1'
 if((Get-FileHash $package -Algorithm SHA256).Hash.ToLowerInvariant()-ne $packagePin-or (Get-FileHash $support -Algorithm SHA256).Hash.ToLowerInvariant()-ne $supportPin){throw 'Released MSIX/dependencies differ from exact tested626 pins'}
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $archive=[IO.Compression.ZipFile]::OpenRead($package)
 try{
  $entry=$archive.GetEntry('native-package-manifest.json');if(!$entry-or $entry.Length-gt 1048576){throw 'Pinned release dependency inventory absent or oversized'}
  # This baseline comes from an independently pinned, previously executed
  # signed release, not from unverified installed files or a fabricated marker.
  $baseline=Join-Path $env:RUNNER_TEMP 'HollowwakePrivatePrepared/GamePayload';New-Item -ItemType Directory -Force $baseline|Out-Null
  [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $baseline 'native-package-manifest.json'),$true)
  if(!$archive.GetEntry('AppxSignature.p7x')){throw 'Pinned package signature absent'}
 }finally{$archive.Dispose()}
 Expand-Archive -LiteralPath $support -DestinationPath (Join-Path $root 'support')
 Import-Certificate -FilePath (Join-Path $root 'support/HollowwakeExperiment.cer') -CertStoreLocation 'Cert:\LocalMachine\Root'|Out-Null
 $dependencies=@('Microsoft.NET.Native.Framework.2.2.appx','Microsoft.NET.Native.Runtime.2.2.appx','Microsoft.VCLibs.x64.14.00.appx')|ForEach-Object{Join-Path $root ('support/Dependencies/x64/'+$_)}
 Add-AppxPackage -Path $package -DependencyPath $dependencies
 $installed=Get-AppxPackage -Name 'Hollowwake.NativeClientExperiment';if(!$installed-or $installed.Version.ToString()-ne '0.6.26.0'-or $installed.Status.ToString()-ne 'Ok'){throw 'Exact released package did not install with valid OS status'}
 @{scope='Exact existing signed release reused for actual client presentation test; no native code rebuilt';packageSha256=$packagePin;supportSha256=$supportPin;packageVersion=$installed.Version.ToString();xboxTested=$false}|ConvertTo-Json|Set-Content (Join-Path $OutputDirectory 'installed-release-pins.json')
}finally{
 if($signedIn){try{$null=Invoke-RestMethod -Method Post -Uri ($origin+'/api/auth/sign-out') -WebSession $session -Headers @{Origin=$origin} -ContentType 'application/json' -Body '{}' -TimeoutSec 30}catch{Write-Host 'Temporary installer session cleanup failed; credential was not exported'}}
 $session=$null
}
