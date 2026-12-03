param([string]$RepositoryRoot,[string]$ReportDirectory,[string]$RuntimeDirectory)
$ErrorActionPreference='Stop'
$source=Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22'
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -property installationPath
& (Join-Path $vs 'MSBuild/Current/Bin/MSBuild.exe') (Join-Path $source 'NativePlatformAdaptersTest.vcxproj') /t:Rebuild /p:Configuration=Release /p:Platform=x64 /nologo 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-platform-test-build.log')
if($LASTEXITCODE){throw 'Production adapter behavior test compilation failed'}
& (Join-Path $source 'bin/PlatformTest/NativePlatformAdaptersTest.exe') (Join-Path $source 'bin/x64/Release/HWKX622.dll') $RuntimeDirectory 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-platform-behavior.log')
if($LASTEXITCODE){throw 'Real production platform adapter behavior failed'}
