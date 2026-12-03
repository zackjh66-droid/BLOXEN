param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$OutputDirectory,
      [Parameter(Mandatory=$true)][string]$ReportDirectory)
$ErrorActionPreference='Stop'
$source=Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22'
$crt=Join-Path $OutputDirectory 'crt-forwarders'
& (Join-Path $source 'Build-CrtForwarders.ps1') -RepositoryRoot $RepositoryRoot -OutputDirectory $crt -ReportDirectory $ReportDirectory
if($LASTEXITCODE){throw 'CRT forwarding tests failed'}
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -property installationPath
$lib=Get-ChildItem (Join-Path $vs 'VC/Tools/MSVC/*/bin/Hostx64/x64/lib.exe')|Sort-Object FullName -Descending|Select-Object -First 1
$definition=Join-Path $OutputDirectory 'HWKX622.def'
python (Join-Path $source 'kernel_definition.py') $definition
if($LASTEXITCODE){throw 'Kernel forwarding definition failed'}
& $lib.FullName /nologo /machine:x64 "/def:$definition" "/out:$OutputDirectory/HWKX622.lib"
if($LASTEXITCODE){throw 'Kernel forwarding export object failed'}
$msbuild=Join-Path $vs 'MSBuild/Current/Bin/MSBuild.exe'
& $msbuild (Join-Path $source 'NativeFileBridge.vcxproj') /t:Rebuild /p:Configuration=Release /p:Platform=x64 /p:GenerateAppxPackageOnBuild=false "/p:Native622ExportObject=$OutputDirectory/HWKX622.exp" /nologo 2>&1|Tee-Object (Join-Path $ReportDirectory 'fixed-kernel-proxy-build.log')
if($LASTEXITCODE){throw 'Actual native file/Windows proxy compilation failed'}
$proxy=Join-Path $source 'bin/x64/Release/HWKX622.dll'
$runtime=Join-Path $crt 'sdk-runtime-test'
$csc=Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
$binary=Join-Path $OutputDirectory 'Win32ForwardersTest.exe'
& $csc /nologo /target:exe /r:System.Web.Extensions.dll "/out:$binary" (Join-Path $source 'Win32ForwardersTest.cs')
if($LASTEXITCODE){throw 'Win32 genuine behavior test compilation failed'}
& $binary $proxy $runtime (Join-Path $source 'win32-forwarders.json') 2>&1|Tee-Object (Join-Path $ReportDirectory 'genuine-win32-behavior.log')
if($LASTEXITCODE){throw 'Real forwarded Win32 behavior failed'}

& (Join-Path $source "Test-PlatformAdapters.ps1") -RepositoryRoot $RepositoryRoot -ReportDirectory $ReportDirectory -RuntimeDirectory $runtime
if($LASTEXITCODE){throw "Native platform behavior failed"}
