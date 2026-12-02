param([Parameter(Mandatory=$true)][string]$RepositoryRoot,
      [Parameter(Mandatory=$true)][string]$OutputDirectory)
$ErrorActionPreference='Stop'
$source=Join-Path $RepositoryRoot 'hollowwake/native-client-0.5.0'
$common=@('/nologo','/std:c++17','/EHsc','/MD','/DWIN32_LEAN_AND_MEAN',
 '/DNOMINMAX','/D_WIN32_WINNT=0x0A00',
 (Join-Path $source 'Native/DataFiles.cpp'),
 (Join-Path $RepositoryRoot 'hollowwake/runtime-native-route/NativeSystem.cpp'))
foreach($variant in @('DataFilesTest','Xbox622DataFilesTest')){
 $exe=Join-Path $env:RUNNER_TEMP ($variant+'.exe')
 & cl.exe @common (Join-Path $source ('tests/'+$variant+'.cpp')) kernel32.lib windowsapp.lib runtimeobject.lib /Fe:$exe 2>&1 |
  Tee-Object (Join-Path $OutputDirectory ($variant+'-build.log'))
 if($LASTEXITCODE){throw "Production file bridge compilation failed: $variant"}
 foreach($mode in @('downloaded','bundled')){
  $scratch=Join-Path $env:RUNNER_TEMP ($variant+'-'+$mode)
  if($mode-eq 'bundled'){& $exe $scratch bundled 2>&1 | Tee-Object (Join-Path $OutputDirectory ($variant+'-'+$mode+'.log'))}
  else{& $exe $scratch 2>&1 | Tee-Object (Join-Path $OutputDirectory ($variant+'-'+$mode+'.log'))}
  if($LASTEXITCODE){throw "Real file routing/protection failed: $variant $mode"}
 }
}
@{result='PASS real file I/O, relative paths, read-only content and packaged-code restrictions for both profiles';
 native622KernelModuleNameExercised=$true;legacy621Preserved=$true;
 xboxGraphicsOrTitleMemoryTested=$false;gameExecuted=$false;xboxTested=$false} |
 ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory 'file-bridge-result.json')
