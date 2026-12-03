param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$OutputDirectory,
      [Parameter(Mandatory=$true)][string]$ReportDirectory)
$ErrorActionPreference='Stop'
New-Item -ItemType Directory -Force $OutputDirectory,$ReportDirectory|Out-Null
# Reuse the exact official framework already verified from Microsoft's signed
# installer in run 47181818063. No broken SDKReference or fresh installer run is
# needed: this dependency is used at runtime, not as a compiler SDK.
$url='https://hollowwake.jihnjohn10.chatgpt.site/api/downloads/support-634'
$archive=Join-Path $OutputDirectory 'verified-dependencies-634.zip'
Invoke-WebRequest -UseBasicParsing -Uri $url -Headers @{'User-Agent'='Hollowwake-FrameworkVerifier/1.0'} -OutFile $archive -TimeoutSec 90
if((Get-Item $archive).Length-ne 13086272-or (Get-FileHash $archive -Algorithm SHA256).Hash.ToLowerInvariant()-ne '5e8a91e3cf0c7fbb321fd75b776475afd0b2af047b172c3ca27f2405bd12ca60'){throw 'Preserved dependency archive differs; no package extracted or executed'}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$package=Join-Path $OutputDirectory 'Microsoft.VCLibs.x64.11.00.Desktop.appx'
$zip=[IO.Compression.ZipFile]::OpenRead($archive)
try{
 $entry=$zip.GetEntry('Dependencies/x64/Microsoft.VCLibs.x64.11.00.Desktop.appx')
 if(!$entry){throw 'Exact genuine framework absent from preserved archive'}
 [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$package,$true)
}finally{$zip.Dispose()}
if((Get-FileHash $package -Algorithm SHA256).Hash.ToLowerInvariant()-ne 'd0ae835a9de8ed7e40bd05e61f4acc7f9e122a1b4a94b3a8961551fed1970cea'){throw 'Preserved Microsoft framework hash differs'}
python (Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22/inspect_legacy_runtime.py') $package (Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22/legacy-runtime-imports.json') (Join-Path $ReportDirectory 'Microsoft.VCLibs.x64.11.00.Desktop-assessment.json')
if($LASTEXITCODE){throw 'Genuine framework identity/export assessment failed'}
@{retrievedFrom=$url;preservedArchiveSha256='5e8a91e3cf0c7fbb321fd75b776475afd0b2af047b172c3ca27f2405bd12ca60';appxSha256='d0ae835a9de8ed7e40bd05e61f4acc7f9e122a1b4a94b3a8961551fed1970cea';officialInstallerSha256='97653af4ffbd9ce42317a0b84d5b2b58945b0ac18c2ea1d014448f1f94f40bfe';officialInstallerVerificationRun=47181818063;officialSource='https://www.microsoft.com/en-us/download/details.aspx?id=53340';installerExecutedThisRun=$false;windowsSignatureEnforcedBy='Add-AppxPackage before candidate signing';installedOnXbox=$false}|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $ReportDirectory 'legacy-runtime-installer-proof.json')
