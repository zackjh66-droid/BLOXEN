param([Parameter(Mandatory=$true)][string]$OutputDirectory)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
$OutputDirectory=(Resolve-Path $OutputDirectory).Path
$native=Join-Path $repo 'hollowwake/native-client-0.5.0'
Push-Location $OutputDirectory
try{
 & cl.exe /nologo /O2 /std:c++17 /EHsc /MD /W4 /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $native 'Native/NativeClientThread.cpp') (Join-Path $native 'tests/NativeClientThreadTest.cpp') kernel32.lib ole32.lib /Fe:NativeClientThreadTest.exe 2>&1|Tee-Object native-thread-build.log
 if($LASTEXITCODE){throw 'Production native thread compilation failed'}
 & .\NativeClientThreadTest.exe (Join-Path $OutputDirectory 'native-thread-results.json') 2>&1|Tee-Object native-thread-test.log
 if($LASTEXITCODE){throw 'Real OS thread/TLS/COM/exit semantics failed'}
 & (Join-Path $repo 'hollowwake/runtime-native-route/native-image/Build-NativeImage.ps1') -OutputDirectory $OutputDirectory
 if($LASTEXITCODE){throw 'Converted EXE export worker integration failed'}
 # Compile the production C++/CX runtime, including the actual Launch action.
 # This check does not build or publish a placeholder APPX.
 & msbuild.exe (Join-Path $native 'Native/Native.vcxproj') /t:Rebuild /p:Configuration=Release /p:Platform=x64 /p:GenerateAppxPackageOnBuild=false /nologo 2>&1|Tee-Object native-runtime-build.log
 if($LASTEXITCODE){throw 'Actual native Launch integration compilation failed'}
 $runtime=Join-Path $native 'Native/bin/x64/Release/HollowwakeClientRuntime.dll'
 & dumpbin.exe /nologo /imports $runtime 2>&1|Tee-Object native-runtime-imports.log
 if($LASTEXITCODE){throw 'Native runtime dependency inspection failed'}
 if(Select-String -Path native-runtime-imports.log -Pattern 'GetExitCodeThread' -SimpleMatch -Quiet){throw 'Exit-code query became an eager launcher dependency'}
 @{scope='Production callback and EXE conversion with owned Windows fixtures; no Fortnite or Xbox execution';passed=$true;launchActionCompiled=$true;convertedImageLoaded=$true;workerAndOriginalEntryExecuted=$true;diagnosticPackagePublished=$false;fortniteExecuted=$false;xboxTested=$false}|ConvertTo-Json|Set-Content handoff-results.json
}finally{Pop-Location}
