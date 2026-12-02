param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$PrivateDirectory,
      [Parameter(Mandatory=$true)][string]$ReportDirectory)
$ErrorActionPreference='Stop'
$source=Join-Path $RepositoryRoot 'hollowwake/native-xbox-6.22'
$prepared=Join-Path $env:RUNNER_TEMP 'HollowwakeNative622Prepared'
New-Item -ItemType Directory -Force $prepared|Out-Null
$exe=Join-Path $prepared 'FortniteClient-XboxOne-Shipping.exe'
$definition=Join-Path $prepared 'HWKX622.def'
python (Join-Path $source 'prepare_client.py') (Join-Path $PrivateDirectory 'FortniteGame/Binaries/XboxOne/FortniteClient-XboxOne-Shipping.exe') $exe $definition (Join-Path $ReportDirectory 'native-client-preparation.json')
if($LASTEXITCODE){throw 'Exact native client preparation failed'}
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -property installationPath
$msbuild=Join-Path $vs 'MSBuild/Current/Bin/MSBuild.exe'
& $msbuild (Join-Path $source 'NativeFileBridge.vcxproj') /t:Rebuild /p:Configuration=Release /p:Platform=x64 /p:GenerateAppxPackageOnBuild=false "/p:Native622ExportDefinition=$definition" /nologo 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-file-proxy-build.log')
if($LASTEXITCODE){throw 'Native protected file proxy compilation failed'}
$proxy=Join-Path $source 'bin/x64/Release/HWKX622.dll'
python (Join-Path $source 'verify_prepared_client.py') $exe $proxy (Join-Path $ReportDirectory 'native-client-preparation.json') (Join-Path $ReportDirectory 'native-proxy-graph.json')
if($LASTEXITCODE){throw 'Native client/proxy export and dependency graph verification failed'}
# No game/OS binary is published or run by this check.
