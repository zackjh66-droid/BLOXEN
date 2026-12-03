param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$PrivateDirectory,
      [Parameter(Mandatory=$true)][string]$ReportDirectory,
      [Parameter(Mandatory=$true)][string]$OutputDirectory)
$ErrorActionPreference='Stop'
$native=Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22'
$legacy=Join-Path $RepositoryRoot 'hollowwake/native-client-0.5.0'
$app=Join-Path $legacy 'App'
$prepared=Join-Path $env:RUNNER_TEMP 'HollowwakeNative622Prepared'
python (Join-Path $native 'prepare_app.py') $RepositoryRoot $PrivateDirectory (Join-Path $prepared 'FortniteClient-XboxOne-Shipping.exe') (Join-Path $native 'bin/x64/Release/HWKX622.dll') (Join-Path $ReportDirectory 'native-client-preparation.json') $app
if($LASTEXITCODE){throw 'Private native application staging failed'}
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -property installationPath
$msbuild=Join-Path $vs 'MSBuild/Current/Bin/MSBuild.exe'
New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
if($env:HOLLOWWAKE_SIGNING_PFX){
 if(!$env:HOLLOWWAKE_SIGNING_PASSWORD){throw 'Persistent signing password missing'}
 $keyFile=Join-Path $env:RUNNER_TEMP ('HollowwakeSigning-'+[Guid]::NewGuid().ToString('N')+'.pfx')
 try{
  [IO.File]::WriteAllBytes($keyFile,[Convert]::FromBase64String($env:HOLLOWWAKE_SIGNING_PFX))
  $password=ConvertTo-SecureString $env:HOLLOWWAKE_SIGNING_PASSWORD -AsPlainText -Force
  $cert=Import-PfxCertificate -FilePath $keyFile -Password $password -CertStoreLocation 'Cert:\CurrentUser\My'
  if(!$cert.HasPrivateKey-or $cert.Subject-ne 'CN=HollowwakeDevelopment'-or $cert.NotAfter-le (Get-Date)){throw 'Persistent signer identity, private key or validity differs'}
 }finally{Remove-Item -LiteralPath $keyFile -Force -ErrorAction SilentlyContinue}
}else{
 # Investigation packages may use an ephemeral key. They cannot be advertised
 # as unattended updates: later keys would not share the installed trust.
 $cert=New-SelfSignedCertificate -Type Custom -Subject 'CN=HollowwakeDevelopment' -KeyExportPolicy NonExportable -HashAlgorithm SHA256 -KeyUsage DigitalSignature -CertStoreLocation 'Cert:\CurrentUser\My' -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3','2.5.29.19={text}')
}
$cer=Join-Path $OutputDirectory 'HollowwakeExperiment.cer'
Export-Certificate -Cert $cert -FilePath $cer|Out-Null
$legacyPackage=Join-Path ${env:ProgramFiles(x86)} 'Microsoft SDKs/Windows Kits/10/ExtensionSDKs/Microsoft.VCLibs.Desktop.110/14.0/AppX/Retail/x64/Microsoft.VCLibs.x64.11.00.Desktop.appx'
if(!(Test-Path $legacyPackage)){throw 'Required genuine Microsoft VC110 x64 framework absent'}
& powershell.exe -NoProfile -File (Join-Path $native 'Register-LegacyRuntime.ps1') -PackagePath $legacyPackage
if($LASTEXITCODE){throw 'Windows builder could not register the genuine legacy framework'}
$project=Join-Path $app 'Hollowwake.csproj'
& $msbuild $project /t:Restore /p:Configuration=Release /p:Platform=x64 /nologo 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-candidate-restore.log')
if($LASTEXITCODE){throw 'Native integrated launcher restore failed'}
& $msbuild $project /t:Rebuild /p:Configuration=Release /p:Platform=x64 /p:GenerateAppxPackageOnBuild=true /p:UapAppxPackageBuildMode=SideloadOnly /p:AppxBundle=Never /p:AppxPackageExtension=.msix /p:AppxPackageSigningEnabled=true "/p:PackageCertificateThumbprint=$($cert.Thumbprint)" "/p:AppxPackageDir=$OutputDirectory\" /nologo 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-candidate-build.log')
if($LASTEXITCODE){throw 'Signed integrated native Xbox package build failed'}
$packages=@(Get-ChildItem $OutputDirectory -Recurse -File -Filter '*.msix')
if($packages.Count-ne 1){throw 'Expected one native integrated MSIX'}
Import-Certificate -FilePath $cer -CertStoreLocation 'Cert:\LocalMachine\Root'|Out-Null
$sign=Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe"|Sort-Object FullName -Descending|Select-Object -First 1
if(!$sign){throw 'Windows SDK signature verifier missing'}
& $sign.FullName verify /pa /v $packages[0].FullName 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-candidate-signature.log')
if($LASTEXITCODE){throw 'Native integrated package signature verification failed'}
python -m pip install --disable-pip-version-check -r (Join-Path $legacy 'tests/package-audit-requirements.txt')
if($LASTEXITCODE){throw 'Pinned signature/catalog verifier installation failed'}
python (Join-Path $legacy 'tests/Verify-PackageMetadata.py') $packages[0].FullName $cer (Join-Path $ReportDirectory 'native-candidate-metadata-audit.json')
if($LASTEXITCODE){throw 'Final native package metadata/catalog/payload audit failed'}
python (Join-Path $native 'verify_candidate.py') $packages[0].FullName (Join-Path $ReportDirectory 'native-client-preparation.json') (Join-Path $ReportDirectory 'native-candidate-audit.json')
if($LASTEXITCODE){throw 'Final signed native-client wiring/content audit failed'}
Copy-Item (Join-Path $ReportDirectory 'native-candidate-audit.json') $OutputDirectory
Copy-Item (Join-Path $native 'INSTALL.txt') $OutputDirectory
$dependencyFolder=Join-Path $OutputDirectory 'Dependencies/x64'
New-Item -ItemType Directory -Force $dependencyFolder|Out-Null
Copy-Item $legacyPackage $dependencyFolder

# The signed file is private. The workflow must encrypt it before any artifact upload.
