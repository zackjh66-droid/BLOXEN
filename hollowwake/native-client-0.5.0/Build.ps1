param([string]$OutputDirectory,[string]$PrivatePreparedDirectory,[string]$PrivateContentDirectory,[string]$PrivateAudioDirectory,[string]$PrivateMesaDirectory)
$ErrorActionPreference='Stop';$source=$PSScriptRoot;$repo=Split-Path $source -Parent
if($PrivatePreparedDirectory-and !$PrivateAudioDirectory){throw 'Private client packaging requires the actual compiled audio provider directory'}
if($PrivateContentDirectory-and !$PrivatePreparedDirectory){throw 'Bundled content requires the real private prepared native client'}
if(Test-Path (Join-Path $source 'App\bundled-content.json')){throw 'Use a fresh source checkout; stale bundled content marker exists'}
if(!$OutputDirectory){$OutputDirectory=Join-Path $source 'artifacts'}
New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
python (Join-Path $source 'tests\VerifiedDownloadTest.py') 2>&1|Tee-Object (Join-Path $OutputDirectory 'verified-download-test.log')
if($LASTEXITCODE){throw 'Pinned archive resume behavior failed'}
python (Join-Path $source 'tests\BundledContentTest.py') 2>&1|Tee-Object (Join-Path $OutputDirectory 'bundled-staging-test.log')
if($LASTEXITCODE){throw 'Bundled staging/hash behavior failed'}
python (Join-Path $source 'tests\FullContentMappingTest.py') 2>&1|Tee-Object (Join-Path $OutputDirectory 'full-mapping-test.log')
if($LASTEXITCODE){throw 'Full content mapping/audit behavior failed'}
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe';$vs=& $vswhere -latest -products '*' -property installationPath;$msbuild=Join-Path $vs 'MSBuild\Current\Bin\MSBuild.exe'
if($PrivatePreparedDirectory){
 $pinExitCode=1;$pinErrorPolicy=$ErrorActionPreference
 try{
  # Native stderr must be collected completely before rejecting the exit code;
  # otherwise Windows PowerShell truncates a Python traceback at its first line.
  $ErrorActionPreference='Continue'
  python (Join-Path $source 'private-package\write_prepared_header.py') $PrivatePreparedDirectory (Join-Path $source 'Native\PreparedClient.generated.h') 2>&1|Tee-Object (Join-Path $OutputDirectory 'initialized-client-pins.log')
  $pinExitCode=$LASTEXITCODE
 }finally{$ErrorActionPreference=$pinErrorPolicy}
 if($pinExitCode){throw 'Exact normally initialized private client pins rejected; inspect initialized-client-pins.log'}
}
& $msbuild (Join-Path $source 'Native\Native.vcxproj') /t:Rebuild /p:Configuration=Release /p:Platform=x64 /p:GenerateAppxPackageOnBuild=false /nologo 2>&1|Tee-Object (Join-Path $OutputDirectory 'native-build.log')
if($LASTEXITCODE){throw 'Native client integration compilation failed'}
& (Join-Path $source 'tests\Test-RelocatedImports.ps1') -OutputDirectory $OutputDirectory 2>&1|Tee-Object (Join-Path $OutputDirectory 'relocated-import-test.log')
if($LASTEXITCODE){throw 'Section-preserving native loader fixture failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'tests\CrashLocationTest.cpp') kernel32.lib /Fe:"$OutputDirectory\CrashLocationTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'crash-location-build.log')
if($LASTEXITCODE){throw 'Crash location production metadata compilation failed'}
& "$OutputDirectory\CrashLocationTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'crash-location-test.log');if($LASTEXITCODE){throw 'Actual owned-code fault did not identify module/RVA and operation'}
& cl.exe /nologo /std:c++17 /EHsc /MD /W4 (Join-Path $source 'tests\Engine621ReflectionTest.cpp') /Fe:"$OutputDirectory\Engine621ReflectionTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'solo-reflection-build.log')
if($LASTEXITCODE){throw 'Exact 6.21 reflection adapter fixture did not compile'}
& "$OutputDirectory\Engine621ReflectionTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'solo-reflection-test.log')
if($LASTEXITCODE){throw 'Exact reflection and fresh-login scheduling fixture failed'}
$native=Join-Path $source 'App';New-Item -ItemType Directory -Force $native|Out-Null
Copy-Item (Join-Path $source 'Native\bin\x64\Release\HollowwakeClientRuntime.dll') $native
& dumpbin.exe /nologo /imports (Join-Path $native 'HollowwakeClientRuntime.dll') 2>&1|Tee-Object (Join-Path $OutputDirectory 'launcher-native-imports.log')
if($LASTEXITCODE){throw 'Launcher mandatory import inspection failed'}
if(Select-String -Path (Join-Path $OutputDirectory 'launcher-native-imports.log') -SimpleMatch 'GetExitCodeThread' -Quiet){throw 'Client exit query must not be an eager API-set dependency of launcher activation'}
& dumpbin.exe /nologo /exports (Join-Path $env:SystemRoot 'System32\wldap32.dll') 2>&1|Tee-Object (Join-Path $OutputDirectory 'windows-wldap-ordinal-reference.log')
if($LASTEXITCODE){throw 'OS ordinal reference read failed'}
& ml64.exe /nologo /c ("/Fo"+(Join-Path $OutputDirectory 'StackProbeFixture.obj')) (Join-Path $source 'tests\StackProbeFixture.asm')
if($LASTEXITCODE){throw 'Original stack-probe ABI fixture assembly failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'tests\StackProbeTest.cpp') (Join-Path $OutputDirectory 'StackProbeFixture.obj') kernel32.lib runtimeobject.lib /Fe:"$OutputDirectory\StackProbeTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'stack-probe-build.log')
if($LASTEXITCODE){throw 'Stack-probe production resolver fixture compilation failed'}
& "$OutputDirectory\StackProbeTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'stack-probe-test.log');if($LASTEXITCODE){throw 'Actual stack-probe ABI/guard-page behavior failed'}
# Converted executable identity uses the original logical path without changing
# OS DLL ownership. This fixture executes only our original small module.
& cl.exe /nologo /std:c++17 /EHsc /MD /LD (Join-Path $source 'tests\PackagedIdentityFixture.cpp') /link /OUT:"$OutputDirectory\OwnedIdentity.dll" 2>&1|Tee-Object (Join-Path $OutputDirectory 'packaged-identity-fixture-build.log')
if($LASTEXITCODE){throw 'Owned identity module compilation failed'}
Copy-Item (Join-Path $OutputDirectory 'OwnedIdentity.dll') (Join-Path $OutputDirectory 'HWOwnedIdentity.dll')
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\PackagedNamespace.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $repo 'runtime-native-route\NativeProxyDispatch.cpp') (Join-Path $source 'tests\PackagedIdentityTest.cpp') kernel32.lib windowsapp.lib runtimeobject.lib /Fe:"$OutputDirectory\PackagedIdentityTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'packaged-identity-build.log')
if($LASTEXITCODE){throw 'Packaged identity compilation failed'}
& "$OutputDirectory\PackagedIdentityTest.exe" (Join-Path $OutputDirectory 'OwnedIdentity.dll') 2>&1|Tee-Object (Join-Path $OutputDirectory 'packaged-identity-test.log');if($LASTEXITCODE){throw 'Converted main identity behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\GraphicsModule.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'tests\GraphicsModuleTest.cpp') kernel32.lib windowsapp.lib runtimeobject.lib /Fe:"$OutputDirectory\GraphicsModuleTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'graphics-module-build.log')
if($LASTEXITCODE){throw 'Graphics module policy compilation failed'}
& "$OutputDirectory\GraphicsModuleTest.exe" (Join-Path $OutputDirectory 'OwnedIdentity.dll') 2>&1|Tee-Object (Join-Path $OutputDirectory 'graphics-module-test.log');if($LASTEXITCODE){throw 'Real graphics provider namespace failed'}
& (Join-Path $source 'tests\Test-DelayLoadPolicy.ps1') -OutputDirectory $OutputDirectory 2>&1|Tee-Object (Join-Path $OutputDirectory 'delay-load-policy-test.log')
if($LASTEXITCODE){throw 'Native normal/delay import policy did not match Windows behavior'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\DesktopCapabilities.cpp') (Join-Path $source 'Native\WglProvider.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'tests\DesktopCapabilitiesTest.cpp') kernel32.lib runtimeobject.lib windowsapp.lib imm32.lib opengl32.lib dwmapi.lib d3d9.lib user32.lib /Fe:"$OutputDirectory\DesktopCapabilitiesTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'desktop-capabilities-build.log')
if($LASTEXITCODE){throw 'Typed desktop API delegation compilation failed'}
& "$OutputDirectory\DesktopCapabilitiesTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'desktop-capabilities-test.log');if($LASTEXITCODE){throw 'Real desktop API delegation behavior differs'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'tests\ControllerStateTest.cpp') /Fe:"$OutputDirectory\ControllerStateTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'controller-state-build.log')
if($LASTEXITCODE){throw 'Controller production state compilation failed'}
& "$OutputDirectory\ControllerStateTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'controller-state-test.log');if($LASTEXITCODE){throw 'Controller translation/lifecycle state failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD (Join-Path $source 'tests\ClientLaunchIdentityTest.cpp') /Fe:"$OutputDirectory\ClientLaunchIdentityTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'client-identity-build.log')
if($LASTEXITCODE){throw 'Game launch identity state compilation failed'}
& "$OutputDirectory\ClientLaunchIdentityTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'client-identity-test.log');if($LASTEXITCODE){throw 'Game launch ticket identity/expiry behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /W4 (Join-Path $source 'tests\ClientServiceConfigTest.cpp') /Fe:"$OutputDirectory\ClientServiceConfigTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'client-service-config-build.log')
if($LASTEXITCODE){throw 'Production MCP configuration merge build failed'}
& "$OutputDirectory\ClientServiceConfigTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'client-service-config-test.log');if($LASTEXITCODE){throw 'Production MCP primary/alternate route merge failed'}
# Focused fixes for the actual Xbox missing-binding inventory. Owned callbacks,
# real scheduling/cancellation, and actual native D3D11 annotation operations.
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\MultimediaTimers.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'tests\MultimediaTimersTest.cpp') kernel32.lib runtimeobject.lib /Fe:"$OutputDirectory\MultimediaTimersTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'multimedia-timers-build.log')
if($LASTEXITCODE){throw 'Multimedia timer production compilation failed'}
& "$OutputDirectory\MultimediaTimersTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'multimedia-timers-test.log');if($LASTEXITCODE){throw 'Real timer cancellation/callback behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\PerformanceMarkers.cpp') (Join-Path $source 'tests\PerformanceMarkersTest.cpp') kernel32.lib d3d11.lib /Fe:"$OutputDirectory\PerformanceMarkersTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'performance-markers-build.log')
if($LASTEXITCODE){throw 'Performance marker production compilation failed'}
& "$OutputDirectory\PerformanceMarkersTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'performance-markers-test.log');if($LASTEXITCODE){throw 'Native annotation dispatch/behavior failed'}
# Original entry fixture validates actual OS thread/TLS/COM/stack behavior.
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\NativeClientThread.cpp') (Join-Path $source 'tests\NativeClientThreadTest.cpp') kernel32.lib ole32.lib /Fe:"$OutputDirectory\NativeClientThreadTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'native-thread-build.log')
if($LASTEXITCODE){throw 'Native entry-thread compilation failed'}
& "$OutputDirectory\NativeClientThreadTest.exe" (Join-Path $OutputDirectory 'native-thread-results.json') 2>&1|Tee-Object (Join-Path $OutputDirectory 'native-thread-test.log');if($LASTEXITCODE){throw 'Native entry-thread behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD (Join-Path $source 'tests\ClientImageStartupTest.cpp') kernel32.lib /Fe:"$OutputDirectory\ClientImageStartupTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'image-startup-build.log')
if($LASTEXITCODE){throw 'Production image startup state compilation failed'}
& "$OutputDirectory\ClientImageStartupTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'image-startup-test.log');if($LASTEXITCODE){throw 'Actual image page transition or bounds/provider validation failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD (Join-Path $source 'tests\ClientCryptoEnvironmentTest.cpp') /Fe:"$OutputDirectory\ClientCryptoEnvironmentTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'crypto-environment-build.log')
if($LASTEXITCODE){throw 'Client crypto configuration compilation failed'}
& "$OutputDirectory\ClientCryptoEnvironmentTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'crypto-environment-test.log');if($LASTEXITCODE){throw 'Real CRT configuration/delegation behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD (Join-Path $source 'tests\PackageBlockVerificationTest.cpp') bcrypt.lib /Fe:"$OutputDirectory\PackageBlockVerificationTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'package-block-test-build.log')
if($LASTEXITCODE){throw 'Signed package block-verifier compilation failed'}
& "$OutputDirectory\PackageBlockVerificationTest.exe";if($LASTEXITCODE){throw 'Signed package block verification behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'tests\PackageMetadataEvidenceTest.cpp') bcrypt.lib /Fe:"$OutputDirectory\PackageMetadataEvidenceTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'package-metadata-evidence-build.log')
if($LASTEXITCODE){throw 'Installed signing-metadata collector compilation failed'}
& "$OutputDirectory\PackageMetadataEvidenceTest.exe" (Join-Path $OutputDirectory 'OwnedMetadataFixture') 2>&1|Tee-Object (Join-Path $OutputDirectory 'package-metadata-evidence-test.log');if($LASTEXITCODE){throw 'Actual metadata hashing and failure boundaries failed'}
# Focused production window/network checks; no game code or repeated graphics demos.
# The historical return-address repair is not used by the initialized route.
# Do not accept its constructed-frame fixture as original-client startup proof.
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\WindowBridge.cpp') (Join-Path $source 'tests\WindowStateTest.cpp') kernel32.lib user32.lib /Fe:"$OutputDirectory\WindowStateTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'window-test-build.log')
if($LASTEXITCODE){throw 'Window state test build failed'}
& "$OutputDirectory\WindowStateTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'window-test.log');if($LASTEXITCODE){throw 'Window state behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\WindowBridge.cpp') (Join-Path $source 'tests\WindowInputTest.cpp') kernel32.lib /Fe:"$OutputDirectory\WindowInputTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'window-input-build.log')
if($LASTEXITCODE){throw 'Production pointer/display test compilation failed'}
& "$OutputDirectory\WindowInputTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'window-input-test.log');if($LASTEXITCODE){throw 'Production pointer/display behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $repo 'client-runtime\graphics\CoreWindowBridge.cpp') (Join-Path $repo 'client-runtime\graphics\WindowedSwapChain.cpp') (Join-Path $repo 'client-runtime\graphics\NativeFactoryBridge.cpp') (Join-Path $source 'tests\SwapChainContractTest.cpp') (Join-Path $source 'Native\WindowBridge.cpp') kernel32.lib user32.lib d3d11.lib dxgi.lib windowsapp.lib /Fe:"$OutputDirectory\SwapChainContractTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'swapchain-contract-build.log')
if($LASTEXITCODE){throw 'Production swapchain contract compilation failed'}
& "$OutputDirectory\SwapChainContractTest.exe" (Join-Path $OutputDirectory 'swapchain-contract-results.json') 2>&1|Tee-Object (Join-Path $OutputDirectory 'swapchain-contract-test.log');if($LASTEXITCODE){throw 'Actual swapchain behavior check failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\NetworkBridge.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'tests\NetworkTest.cpp') kernel32.lib ws2_32.lib runtimeobject.lib /Fe:"$OutputDirectory\NetworkTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'network-test-build.log')
if($LASTEXITCODE){throw 'Network test build failed'}
& "$OutputDirectory\NetworkTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'network-test.log');if($LASTEXITCODE){throw 'Network behavior failed'}
# Actual OS LDAP parser/allocation behavior via an original loopback server.
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\LdapProvider.cpp') (Join-Path $source 'Native\NetworkBridge.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'tests\LdapProviderTest.cpp') kernel32.lib ws2_32.lib runtimeobject.lib /Fe:"$OutputDirectory\LdapProviderTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'ldap-provider-build.log')
if($LASTEXITCODE){throw 'LDAP production adapter compilation failed'}
& "$OutputDirectory\LdapProviderTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'ldap-provider-test.log');if($LASTEXITCODE){throw 'LDAP native provider/endpoint policy behavior failed'}
# Native Web transports must pass real socket/HTTP tests, not return constants.
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\WebProvider.cpp') (Join-Path $source 'Native\NetworkBridge.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'tests\WebProviderTest.cpp') kernel32.lib ws2_32.lib runtimeobject.lib /Fe:"$OutputDirectory\WebProviderTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'web-provider-build.log')
if($LASTEXITCODE){throw 'Native Web adapter compilation failed'}
& "$OutputDirectory\WebProviderTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'web-provider-test.log');if($LASTEXITCODE){throw 'Native Web adapter behavior failed'}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX (Join-Path $source 'Native\ReadOnlyPlatform.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'Native\DataFiles.cpp') (Join-Path $source 'tests\ReadOnlyPlatformTest.cpp') kernel32.lib runtimeobject.lib gdi32.lib windowsapp.lib /Fe:"$OutputDirectory\ReadOnlyPlatformTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'readonly-platform-build.log')
if($LASTEXITCODE){throw 'Read-only platform query compilation failed'}
& "$OutputDirectory\ReadOnlyPlatformTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'readonly-platform-test.log');if($LASTEXITCODE){throw 'Actual OS proxy query behavior failed'}
& (Join-Path $source 'tests\Test-DataExports.ps1') -OutputDirectory $OutputDirectory 2>&1|Tee-Object (Join-Path $OutputDirectory 'data-export-test.log')
if($LASTEXITCODE){throw 'Native DATA export fixture failed'}
& (Join-Path $source 'tests\Test-ClientProxies.ps1') -OutputDirectory $OutputDirectory -RuntimeLibrary (Join-Path $source 'Native\bin\x64\Release\HollowwakeClientRuntime.lib') 2>&1|Tee-Object (Join-Path $OutputDirectory 'client-proxy-build.log')
if($LASTEXITCODE){throw 'Exact dependency proxy build failed'}
if($PrivatePreparedDirectory){
 if(!$PrivateAudioDirectory){throw 'Real DirectSound integration requires the reviewed built audio provider directory; do not package missing providers'}
 $audioReceipt=Get-Content (Join-Path $PrivateAudioDirectory 'audio-build.json') -Raw|ConvertFrom-Json
 $providerInventory=Get-Content (Join-Path $PrivateAudioDirectory 'provider-imports.json') -Raw|ConvertFrom-Json
 $extraCode=@()
 if($PrivateMesaDirectory){
  $behavior=Get-Content (Join-Path (Split-Path $PrivateMesaDirectory -Parent) 'native-wgl-probe.json') -Raw|ConvertFrom-Json
  if($behavior.hresult-ne 0-or !$behavior.pixelReadback-or !$behavior.compositionPresent-or !$behavior.currentContextAndGuestDc-or $behavior.gameExecuted-or $behavior.xboxTested){throw 'Mesa private inclusion requires the actual owned UWP behavior receipt'}
  $mesaInventory=Get-Content (Join-Path $PrivateMesaDirectory 'provider-imports.json') -Raw|ConvertFrom-Json
  $extraCode=@('HWMGL.dll','libgallium_wgl.dll','libglapi.dll','DXIL.dll')
  if($mesaInventory.files.Count-ne 4){throw 'Unexpected Mesa provider inventory'}
  foreach($name in $extraCode){
   $record=@($mesaInventory.files|Where-Object file -eq $name);$path=Join-Path $PrivateMesaDirectory $name
   if($record.Count-ne 1-or (Get-Item $path).Length-ne $record[0].bytes-or (Get-FileHash $path -Algorithm SHA256).Hash.ToLowerInvariant()-ne $record[0].sha256){throw 'Mesa provider bytes differ from compiled inventory'}
   Copy-Item $path (Join-Path $source 'App')
  }
  $providerInventory.files=@($providerInventory.files)+@($mesaInventory.files)
  $mesaSource=Join-Path $OutputDirectory 'LicensedMesaSource';New-Item -ItemType Directory -Force $mesaSource|Out-Null
  foreach($name in @('mesa-source.tar.gz','directx-headers-source.tar.gz','prepare_mesa.py','CoreWindowGdi.cpp','Build-Mesa.ps1','mesa-source-review.json','mesa-build.json','provider-imports.json','dxil-redistributable.json','DXIL-LICENSE-MS.txt','DXIL-LICENSE-LLVM.txt','DXIL-distributable-files.txt')){Copy-Item (Join-Path $PrivateMesaDirectory $name) $mesaSource}
 }
 $providerInventory.additionalUniquePairs=@($providerInventory.files|ForEach-Object {$_.imports}|ForEach-Object {$_.module.ToLowerInvariant()+'!'+$_.symbol}|Sort-Object -Unique).Count
 $providerInventory|ConvertTo-Json -Depth 14|Set-Content -Encoding ASCII (Join-Path $source 'App\provider-imports.json')
 $licensedSource=Join-Path $OutputDirectory 'LicensedAudioSource';New-Item -ItemType Directory -Force $licensedSource|Out-Null
 foreach($name in @('dsoal.tar.gz','openal-soft.tar.gz','prepare_audio.py','Build-Audio.ps1','source-review.json')){Copy-Item (Join-Path $PrivateAudioDirectory $name) $licensedSource}
 Copy-Item (Join-Path $source 'Native\AudioModule.cpp') $licensedSource
 foreach($audioName in @('HWAUD.dll','dsoal-aldrv.dll')){
  $audioPath=Join-Path $PrivateAudioDirectory $audioName
  $expectedAudio=if($audioName-eq 'HWAUD.dll'){$audioReceipt.dsoalSha256}else{$audioReceipt.openalSha256}
  if((Get-FileHash $audioPath -Algorithm SHA256).Hash.ToLowerInvariant()-ne $expectedAudio){throw 'Compiled audio provider hash differs from build receipt'}
  Copy-Item $audioPath (Join-Path $source 'App')
 }
 & (Join-Path $source 'private-package\Build-Proxies.ps1') -PreparedDirectory $PrivatePreparedDirectory -RuntimeLibrary (Join-Path $source 'Native\bin\x64\Release\HollowwakeClientRuntime.lib')
 Copy-Item (Join-Path $PrivatePreparedDirectory 'GamePayload\*') (Join-Path $source 'App') -Recurse -Force
 $privatePlan=Get-Content (Join-Path $PrivatePreparedDirectory 'plan.json') -Raw|ConvertFrom-Json
 $codePaths=@($privatePlan.files|ForEach-Object {$_.packageRelativePath})+@($privatePlan.proxyDlls|ForEach-Object {$_.proxyDll})+@('HollowwakeClientRuntime.dll','HWAUD.dll','dsoal-aldrv.dll')+$extraCode
 $codeRecords=@(foreach($relative in $codePaths){$file=Get-Item (Join-Path (Join-Path $source 'App') $relative);@{path=$relative;bytes=$file.Length;sha256=(Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}})
 @{schema=1;build='6.21-CL-4526925';providerVariant=$(if($PrivateMesaDirectory){'audio-mesa'}else{'audio'});files=$codeRecords}|ConvertTo-Json -Depth 5|Set-Content -Encoding UTF8 (Join-Path $source 'App\package-code-index.json')
 $privateManifest=Join-Path $source 'App\Package.appxmanifest';(Get-Content $privateManifest -Raw).Replace('Version="0.5.0.0"','Version="0.6.37.0"')|Set-Content -Encoding UTF8 $privateManifest
}
if($PrivateContentDirectory){
 python (Join-Path $source 'private-package\bundle_content.py') --prepared $PrivateContentDirectory --copy-to (Join-Path $source 'App') --manifest (Join-Path $source 'App\ContentPlan621.json')
 if($LASTEXITCODE){throw 'Private bundled content preparation failed'}
}
& cl.exe /nologo /std:c++17 /EHsc /MD /DWIN32_LEAN_AND_MEAN /DNOMINMAX /D_WIN32_WINNT=0x0A00 (Join-Path $source 'Native\DataFiles.cpp') (Join-Path $repo 'runtime-native-route\NativeSystem.cpp') (Join-Path $source 'tests\DataFilesTest.cpp') kernel32.lib windowsapp.lib runtimeobject.lib /Fe:"$OutputDirectory\DataFilesTest.exe" 2>&1|Tee-Object (Join-Path $OutputDirectory 'data-test-build.log')
if($LASTEXITCODE){throw 'Data route test build failed'}
& "$OutputDirectory\DataFilesTest.exe" (Join-Path $OutputDirectory 'OwnDataFixture') 2>&1|Tee-Object (Join-Path $OutputDirectory 'data-test.log');if($LASTEXITCODE){throw 'Actual data routing failed'}
& "$OutputDirectory\DataFilesTest.exe" (Join-Path $OutputDirectory 'OwnedBundledDataFixture') bundled 2>&1|Tee-Object (Join-Path $OutputDirectory 'bundled-data-test.log');if($LASTEXITCODE){throw 'Actual bundled-data routing failed'}
$csc=Join-Path $vs 'MSBuild\Current\Bin\Roslyn\csc.exe'
& $csc /nologo /langversion:7.3 ("/out:"+(Join-Path $OutputDirectory 'CodeInventoryTest.exe')) (Join-Path $source 'App\Services\CodeInventory.cs') (Join-Path $source 'tests\CodeInventoryTest.cs') 2>&1|Tee-Object (Join-Path $OutputDirectory 'code-inventory-build.log')
if($LASTEXITCODE){throw 'Signed code inventory test build failed'}
& (Join-Path $OutputDirectory 'CodeInventoryTest.exe') 2>&1|Tee-Object (Join-Path $OutputDirectory 'code-inventory-test.log');if($LASTEXITCODE){throw 'Exact signed dependency/provider set checks failed'}
& $csc /nologo /langversion:7.3 ("/out:"+(Join-Path $OutputDirectory 'DiagnosticSanitizerTest.exe')) (Join-Path $source 'App\Services\DiagnosticSanitizer.cs') (Join-Path $source 'App\Services\ManagedFailure.cs') (Join-Path $source 'tests\DiagnosticSanitizerTest.cs') 2>&1|Tee-Object (Join-Path $OutputDirectory 'diagnostic-sanitizer-build.log')
if($LASTEXITCODE){throw 'Diagnostic sanitizer compilation failed'}
& (Join-Path $OutputDirectory 'DiagnosticSanitizerTest.exe') 2>&1|Tee-Object (Join-Path $OutputDirectory 'diagnostic-sanitizer-test.log');if($LASTEXITCODE){throw 'Diagnostic secret/field boundary tests failed'}
& $csc /nologo /langversion:7.3 ("/out:"+(Join-Path $OutputDirectory 'LauncherRecoveryTest.exe')) (Join-Path $source 'App\Services\LauncherRecovery.cs') (Join-Path $source 'tests\LauncherRecoveryTest.cs') 2>&1|Tee-Object (Join-Path $OutputDirectory 'launcher-recovery-build.log')
if($LASTEXITCODE){throw 'Launcher recovery production compilation failed'}
& (Join-Path $OutputDirectory 'LauncherRecoveryTest.exe') 2>&1|Tee-Object (Join-Path $OutputDirectory 'launcher-recovery-test.log')
if($LASTEXITCODE){throw 'Interrupted launcher operations did not enter recovery or preserve files'}
& $csc /nologo /langversion:7.3 /r:System.Net.Http.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll ("/out:"+(Join-Path $OutputDirectory 'ContentTransferTest.exe')) (Join-Path $source 'App\Services\ContentTransfer.cs') (Join-Path $source 'tests\ContentTransferTest.cs') 2>&1|Tee-Object (Join-Path $OutputDirectory 'content-test-build.log')
if($LASTEXITCODE){throw 'Shared content-transfer test compilation failed'}
& (Join-Path $OutputDirectory 'ContentTransferTest.exe') 2>&1|Tee-Object (Join-Path $OutputDirectory 'content-test.log')
if($LASTEXITCODE){throw 'Shared content-transfer behavior failed'}
& (Join-Path $source 'tests\Test-StartupImport.ps1') -OutputDirectory $OutputDirectory 2>&1|Tee-Object (Join-Path $OutputDirectory 'startup-import-test.log')
if($LASTEXITCODE){throw 'Startup import test failed'}
& $csc /nologo /langversion:7.3 /r:System.Net.Http.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll ("/out:"+(Join-Path $OutputDirectory 'IndexedContentTransferTest.exe')) (Join-Path $source 'App\Services\ContentTransfer.cs') (Join-Path $source 'App\Services\IndexedContentTransfer.cs') (Join-Path $source 'App\Services\SequentialContentTransfer.cs') (Join-Path $source 'tests\IndexedContentTransferTest.cs') 2>&1|Tee-Object (Join-Path $OutputDirectory 'indexed-content-test-build.log')
if($LASTEXITCODE){throw 'Indexed content transfer compilation failed'}
& (Join-Path $OutputDirectory 'IndexedContentTransferTest.exe') 2>&1|Tee-Object (Join-Path $OutputDirectory 'indexed-content-test.log')
if($LASTEXITCODE){throw 'Actual range/decompression/resume/integrity tests failed'}
$cert=New-SelfSignedCertificate -Type Custom -Subject 'CN=HollowwakeDevelopment' -KeyExportPolicy NonExportable -HashAlgorithm SHA256 -KeyUsage DigitalSignature -CertStoreLocation 'Cert:\CurrentUser\My' -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3','2.5.29.19={text}')
Export-Certificate -Cert $cert -FilePath (Join-Path $OutputDirectory 'HollowwakeExperiment.cer')|Out-Null
$packageExtension=if($PrivatePreparedDirectory){'.msix'}else{'.appx'}
$project=Join-Path $source 'App\Hollowwake.csproj'
& $msbuild $project /t:Restore /p:Configuration=Release /p:Platform=x64 /nologo 2>&1|Tee-Object (Join-Path $OutputDirectory 'restore.log');if($LASTEXITCODE){throw 'Managed restore failed'}
& $msbuild $project /t:Rebuild /p:Configuration=Release /p:Platform=x64 /p:GenerateAppxPackageOnBuild=true /p:UapAppxPackageBuildMode=SideloadOnly /p:AppxBundle=Never "/p:AppxPackageExtension=$packageExtension" /p:AppxPackageSigningEnabled=true "/p:PackageCertificateThumbprint=$($cert.Thumbprint)" "/p:AppxPackageDir=$OutputDirectory\" /nologo 2>&1|Tee-Object (Join-Path $OutputDirectory 'managed-build.log');if($LASTEXITCODE){throw 'Managed APPX build failed'}
$appx=Get-ChildItem -Recurse $OutputDirectory -File|Where-Object {$_.Name-like 'Hollowwake_*'-and $_.Extension-in @('.appx','.msix')}|Select-Object -First 1;if(!$appx){throw 'APPX not produced'}
Import-Certificate -FilePath (Join-Path $OutputDirectory 'HollowwakeExperiment.cer') -CertStoreLocation 'Cert:\LocalMachine\Root'|Out-Null
$sdk=Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin\10.0.19041.0\x64'
& (Join-Path $sdk 'signtool.exe') verify /pa /v $appx.FullName 2>&1|Tee-Object (Join-Path $OutputDirectory 'signature.log');if($LASTEXITCODE){throw 'APPX signature verification failed'}
# Audit the final signature-bound footprint files and catalog membership too;
# payload block hashes alone cannot detect stale or altered signing metadata.
python -m pip install --disable-pip-version-check -r (Join-Path $source 'tests\package-audit-requirements.txt')
if($LASTEXITCODE){throw 'Pinned final-package metadata verifier unavailable'}
python (Join-Path $source 'tests\Verify-PackageMetadata.py') $appx.FullName (Join-Path $OutputDirectory 'HollowwakeExperiment.cer') (Join-Path $OutputDirectory 'package-metadata-audit.json')
if($LASTEXITCODE){throw 'Final signed package metadata/catalog/payload verification failed'}
python (Join-Path $source 'tests\PackageMetadataMutationTest.py') $appx.FullName (Join-Path $OutputDirectory 'HollowwakeExperiment.cer')
if($LASTEXITCODE){throw 'Final-package verifier accepted changed signature, metadata or payload'}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$package=[IO.Compression.ZipFile]::OpenRead($appx.FullName)
try {
 if(!($package.Entries|Where-Object FullName -eq 'HollowwakeClientRuntime.dll')){throw 'Native runtime absent from package'}
 if(!($package.Entries|Where-Object FullName -eq 'AppxSignature.p7x')){throw 'Package signature missing'}
 if($PrivateContentDirectory){
  $contentPlan=Get-Content (Join-Path $source 'App\ContentPlan621.json') -Raw|ConvertFrom-Json
  if(!$package.GetEntry('bundled-content.json')){throw 'Bundled content mode marker absent'}
  foreach($record in $contentPlan.files){
   $entry=$package.GetEntry($record.path)
   if(!$entry-or $entry.Length-ne $record.bytes){throw 'Bundled content omitted or resized by packaging'}
   $stream=$entry.Open();$algorithm=[Security.Cryptography.SHA256]::Create()
   try{$actual=([BitConverter]::ToString($algorithm.ComputeHash($stream))).Replace('-','').ToLowerInvariant()}finally{$stream.Dispose();$algorithm.Dispose()}
   if($actual-ne $record.sha256){throw 'Packaged game content differs from inspected file hash'}
  }
  @{result='PASS signed package contains all pinned data files';files=$contentPlan.files.Count;trimmedFiles=@();gameExecuted=$false}|ConvertTo-Json|Set-Content (Join-Path $OutputDirectory 'bundled-content-audit.json')
 }
 if($PrivatePreparedDirectory){
  $plan=Get-Content (Join-Path $PrivatePreparedDirectory 'plan.json') -Raw|ConvertFrom-Json
  if($plan.initializedClient-and ($plan.windowedViewportPatch-or !$plan.windowedViewportAudit-or $plan.windowedViewportAudit.verifiedOriginalInstructions.Count-ne 3-or $plan.windowedViewportAudit.changes.Count-ne 0-or $plan.windowedViewportAudit.instructionsChanged-or $plan.windowedViewportAudit.controlFlowChanged-or $plan.windowedViewportAudit.checksRemoved-or !$plan.windowedViewportAudit.requiresNativeHwnd)){throw 'Unchanged original native-HWND DXGI request audit missing or invalid'}
  foreach($record in $plan.files){
   $entry=$package.GetEntry($record.packageRelativePath)
   if(!$entry-or $entry.Length-ne $record.bytes){throw 'Prepared native image omitted or resized by packaging'}
   $stream=$entry.Open();$algorithm=[Security.Cryptography.SHA256]::Create()
   try{$actual=([BitConverter]::ToString($algorithm.ComputeHash($stream))).Replace('-','').ToLowerInvariant()}finally{$stream.Dispose();$algorithm.Dispose()}
   if($actual-ne $record.sha256){throw 'Packaged game image differs from private preparation hash'}
  }
  foreach($proxy in $plan.proxyDlls){if(!$package.GetEntry($proxy.proxyDll)){throw 'Native import proxy missing from private APPX'}}
  $codeIndex=$package.GetEntry('package-code-index.json');if(!$codeIndex){throw 'Signed client code index missing'}
  $reader=[IO.StreamReader]::new($codeIndex.Open());try{$codePlan=$reader.ReadToEnd()|ConvertFrom-Json}finally{$reader.Dispose()}
  $expectedCodePaths=@($plan.files|ForEach-Object {$_.packageRelativePath})+@($plan.proxyDlls|ForEach-Object {$_.proxyDll})+@('HollowwakeClientRuntime.dll','HWAUD.dll','dsoal-aldrv.dll')+$extraCode
  $expectedCodePaths=@($expectedCodePaths|Sort-Object -Unique);$actualCodePaths=@($codePlan.files|ForEach-Object {$_.path})
  if($actualCodePaths.Count-ne $expectedCodePaths.Count-or @($actualCodePaths|Sort-Object -Unique).Count-ne $actualCodePaths.Count-or @(Compare-Object $expectedCodePaths @($actualCodePaths|Sort-Object)).Count){throw 'Installed client code index differs from exact prepared dependency/provider set'}
  foreach($record in $codePlan.files){$entry=$package.GetEntry($record.path);if(!$entry-or $entry.Length-ne $record.bytes){throw 'Installed client code missing/resized'};$hash=[Security.Cryptography.SHA256]::Create();$stream=$entry.Open();try{$actual=([BitConverter]::ToString($hash.ComputeHash($stream))).Replace('-','').ToLowerInvariant()}finally{$stream.Dispose();$hash.Dispose()};if($actual-ne $record.sha256){throw 'Installed client code hash differs'}}
  @{result='PASS private signed APPX contents match prepared hashes';images=$plan.files.Count;proxies=$plan.proxyDlls.Count;fortniteExecuted=$false;publiclyUploaded=$false}|ConvertTo-Json|Set-Content (Join-Path $OutputDirectory 'private-package-audit.json')
 }
}finally{$package.Dispose()}
@{result='PASS compiled and development signature verified';xboxTested=$false;fortniteExecuted=$false;gamePayloadIncluded=[bool]$PrivatePreparedDirectory;allContentBundled=[bool]$PrivateContentDirectory;route='HWAttemptPackagedClient';nativePathWired=$true}|ConvertTo-Json|Set-Content (Join-Path $OutputDirectory 'package-results.json')
if(!$PrivatePreparedDirectory){
 & (Join-Path $source 'Test-NativePreflight.ps1') -PackagePath $appx.FullName -OutputDirectory $OutputDirectory
 python (Join-Path $source 'tests\compare_imports.py') $OutputDirectory 2>&1|Tee-Object (Join-Path $OutputDirectory 'import-comparison.log')
 if($LASTEXITCODE){throw 'Fixed inventory comparison failed'}
}else{
 # Exercise the deliverable's ordinary opening path, including reopen, rather
 # than accepting only a different public helper package's preflight result.
 & (Join-Path $source 'tests\Test-LauncherStartup.ps1') -PackagePath $appx.FullName -OutputDirectory $OutputDirectory
}
Get-FileHash $appx.FullName -Algorithm SHA256|Select-Object Path,Hash|ConvertTo-Json|Set-Content (Join-Path $OutputDirectory 'package-hash.json')
