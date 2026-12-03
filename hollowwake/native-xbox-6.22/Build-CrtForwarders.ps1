param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$OutputDirectory,
      [Parameter(Mandatory=$true)][string]$ReportDirectory)
$ErrorActionPreference='Stop'
$source=Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22'
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -property installationPath
$lib=Get-ChildItem (Join-Path $vs 'VC/Tools/MSVC/*/bin/Hostx64/x64/lib.exe')|Sort-Object FullName -Descending|Select-Object -First 1
$link=Join-Path $lib.Directory.FullName 'link.exe'
New-Item -ItemType Directory -Force $ReportDirectory|Out-Null
python (Join-Path $source 'crt_forwarders.py') definitions $OutputDirectory
if($LASTEXITCODE){throw 'CRT definition generation failed'}
foreach($definition in Get-ChildItem $OutputDirectory -Filter '*.def'){
 $base=Join-Path $OutputDirectory $definition.BaseName
 & $lib.FullName /nologo /machine:x64 "/def:$($definition.FullName)" "/out:$base.lib"
 if($LASTEXITCODE){throw 'Genuine CRT export object generation failed'}
 & $link /nologo /dll /noentry /nodefaultlib /machine:x64 /dynamicbase /nxcompat /appcontainer "/out:$base.dll" "$base.exp"
 if($LASTEXITCODE){throw 'No-code CRT forwarder link failed'}
}
$appx=Join-Path ${env:ProgramFiles(x86)} 'Microsoft SDKs/Windows Kits/10/ExtensionSDKs/Microsoft.VCLibs/14.0/AppX/Retail/x64/Microsoft.VCLibs.x64.14.00.appx'
if(!(Test-Path $appx)){throw 'Genuine installed Microsoft x64 UWP CRT SDK package unavailable'}
python (Join-Path $source 'crt_forwarders.py') verify $OutputDirectory --appx $appx --report (Join-Path $ReportDirectory 'genuine-crt-forwarders.json')
if($LASTEXITCODE){throw 'Actual genuine CRT export verification failed'}
# Copy genuine SDK DLLs only into a private test directory, never into a game
# package. Production uses the installed Microsoft framework dependency.
$runtime=Join-Path $OutputDirectory 'sdk-runtime-test'
New-Item -ItemType Directory -Force $runtime|Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=[IO.Compression.ZipFile]::OpenRead($appx)
try{foreach($entry in $zip.Entries){if($entry.FullName.EndsWith('.dll')){[IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $runtime ([IO.Path]::GetFileName($entry.FullName))),$false)}}}finally{$zip.Dispose()}
$csc=Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
$binary=Join-Path $OutputDirectory 'CrtForwardersTest.exe'
& $csc /nologo /target:exe /r:System.Web.Extensions.dll "/out:$binary" (Join-Path $source 'CrtForwardersTest.cs')
if($LASTEXITCODE){throw 'CRT genuine export behavior test compilation failed'}
& $binary $OutputDirectory $runtime (Join-Path $source 'crt-forwarders.json') 2>&1|Tee-Object (Join-Path $ReportDirectory 'genuine-crt-behavior.log')
if($LASTEXITCODE){throw 'Genuine CRT forwarded-address/behavior test failed'}
