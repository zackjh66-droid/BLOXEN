param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$ReportDirectory)
$ErrorActionPreference='Stop'
New-Item -ItemType Directory -Force $ReportDirectory|Out-Null
$csc=Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
$probe=Join-Path $RepositoryRoot 'hollowwake/native-client-0.5.0/App/Services/NativeImportProbe.cs'
$test=Join-Path $RepositoryRoot 'hollowwake/native-client-0.5.0/tests/NativeImportProbeTest.cs'
$binary=Join-Path $ReportDirectory 'NativeImportProbeTest.exe'
& $csc /nologo /target:exe "/out:$binary" $probe $test
if($LASTEXITCODE){throw 'Native import probe behavior test compilation failed'}
& $binary 2>&1|Tee-Object (Join-Path $ReportDirectory 'native-import-probe-behavior.log')
if($LASTEXITCODE){throw 'Real OS loader behavior test failed'}
