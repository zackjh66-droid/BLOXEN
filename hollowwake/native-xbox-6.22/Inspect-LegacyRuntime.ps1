param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$OutputDirectory,
      [Parameter(Mandatory=$true)][string]$ReportDirectory)
$ErrorActionPreference='Stop'
New-Item -ItemType Directory -Force $OutputDirectory,$ReportDirectory|Out-Null
$installer=Join-Path $OutputDirectory 'vc_uwpdesktop.110.exe'
$url='https://download.microsoft.com/download/3/b/c/3bc60f47-6a7c-4d46-8cfb-c2e746ef336e/vc_uwpdesktop.110.exe'
Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $installer -TimeoutSec 60
if((Get-FileHash $installer -Algorithm SHA256).Hash.ToLowerInvariant()-ne '97653af4ffbd9ce42317a0b84d5b2b58945b0ac18c2ea1d014448f1f94f40bfe'){throw 'Official legacy SDK installer hash differs'}
$signature=Get-AuthenticodeSignature $installer
if($signature.Status-ne 'Valid'-or $signature.SignerCertificate.Subject-notmatch 'CN=Microsoft Corporation,'){throw 'Microsoft installer trust/publisher verification failed'}
$process=Start-Process -FilePath $installer -ArgumentList '/quiet','/norestart' -PassThru
if(!$process.WaitForExit(180000)){throw 'Official legacy SDK installation exceeded bounded wait'}
if($process.ExitCode-notin @(0,3010)){throw "Official legacy SDK installer failed: $($process.ExitCode)"}
$base=Join-Path ${env:ProgramFiles(x86)} 'Microsoft SDKs/Windows Kits/10/ExtensionSDKs'
$packages=@(Get-ChildItem $base -Recurse -Filter '*11.00*.appx'|Where-Object{$_.FullName-match '[\\/]x64[\\/]'})
if(!$packages.Count){throw 'Official legacy x64 framework packages absent after installation'}
foreach($package in $packages){
 python (Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22/inspect_legacy_runtime.py') $package.FullName (Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22/legacy-runtime-imports.json') (Join-Path $ReportDirectory ($package.BaseName+'-assessment.json'))
 if($LASTEXITCODE){throw 'Legacy runtime metadata/export assessment failed'}
}
@{installerSha256='97653af4ffbd9ce42317a0b84d5b2b58945b0ac18c2ea1d014448f1f94f40bfe';publisher=$signature.SignerCertificate.Subject;signatureStatus=$signature.Status.ToString();packagesInspected=$packages.Count;installedOnXbox=$false;source='https://www.microsoft.com/en-us/download/details.aspx?id=53340'}|ConvertTo-Json|Set-Content (Join-Path $ReportDirectory 'legacy-runtime-installer-proof.json')
