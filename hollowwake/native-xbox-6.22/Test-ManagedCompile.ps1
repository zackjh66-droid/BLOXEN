param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$ReportDirectory)
$ErrorActionPreference='Stop'
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -property installationPath
$msbuild=Join-Path $vs 'MSBuild/Current/Bin/MSBuild.exe'
$project=Join-Path $RepositoryRoot 'hollowwake/native-client-0.5.0/App/Hollowwake.csproj'
& $msbuild $project /t:Restore /p:Configuration=Debug /p:Platform=x64 /nologo 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-managed-restore.log')
if($LASTEXITCODE){throw 'Managed launcher restore failed'}
& $msbuild $project /t:Build /p:Configuration=Debug /p:Platform=x64 /p:GenerateAppxPackageOnBuild=false /p:AppxPackageSigningEnabled=false /nologo 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-managed-compile.log')
if($LASTEXITCODE){throw 'Managed launcher/native content coordinator compilation failed'}
