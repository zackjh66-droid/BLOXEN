param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$OutputDirectory)
$ErrorActionPreference='Stop'
$source=Join-Path $RepositoryRoot 'hollowwake/native-client-0.5.0'
$csc="${env:ProgramFiles}\Microsoft Visual Studio\2022\Enterprise\MSBuild\Current\Bin\Roslyn\csc.exe"
foreach($test in @('ContentTransferTest','IndexedContentTransferTest','Xbox622IndexedContentTransferTest')){
 $exe=Join-Path $env:RUNNER_TEMP ($test+'.exe')
 & $csc /nologo /langversion:7.3 /r:System.Net.Http.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /out:$exe (Join-Path $source 'App/Services/ContentTransfer.cs') (Join-Path $source 'App/Services/IndexedContentTransfer.cs') (Join-Path $source 'App/Services/SequentialContentTransfer.cs') (Join-Path $source ('tests/'+$test+'.cs')) 2>&1 |
  Tee-Object (Join-Path $OutputDirectory ($test+'-build.log'))
 if($LASTEXITCODE){throw "Content-transfer compilation failed: $test"}
 & $exe 2>&1|Tee-Object (Join-Path $OutputDirectory ($test+'.log'))
 if($LASTEXITCODE){throw "Actual content-transfer behavior failed: $test"}
}
$archiveTest=Join-Path $env:RUNNER_TEMP 'Xbox622ArchiveSourceTest.exe'
& $csc /nologo /langversion:7.3 /r:System.Net.Http.dll /out:$archiveTest (Join-Path $source 'App/Services/Xbox622ArchiveSource.cs') (Join-Path $source 'tests/Xbox622ArchiveSourceTest.cs') 2>&1 |
 Tee-Object (Join-Path $OutputDirectory 'Xbox622ArchiveSourceTest-build.log')
if($LASTEXITCODE){throw 'Native archive-source compilation failed'}
& $archiveTest 2>&1|Tee-Object (Join-Path $OutputDirectory 'Xbox622ArchiveSourceTest.log')
if($LASTEXITCODE){throw 'Native archive-source redirect/security behavior failed'}
@{result='PASS native622 and preserved legacy transfers, real fixture HTTP, integrity failures, revocation/cancellation, profile isolation and no credentials sent to the asset host';
 fullNativeGameInstalled=$false;gameExecuted=$false;xboxTested=$false} |
 ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory 'native-content-transfer-result.json')
