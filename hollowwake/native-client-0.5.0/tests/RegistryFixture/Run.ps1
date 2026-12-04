$ErrorActionPreference='Stop'
$repo=(Resolve-Path "$PSScriptRoot/../../../..").Path
$out=Join-Path $repo 'artifacts/registry-behavior';New-Item -ItemType Directory -Force $out|Out-Null
$stage=Join-Path $env:RUNNER_TEMP 'HollowwakeRegistryFixture';New-Item -ItemType Directory -Force $stage|Out-Null
Copy-Item "$PSScriptRoot/bin/x64/Release/RegistryFixture.exe" $stage
Copy-Item "$repo/hollowwake/native-client-0.5.0/App/Assets/Square150x150Logo.png" "$stage/Logo.png"
$identity='Hollowwake.RegistryBehaviorFixture'
@'
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10" xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10" xmlns:mp="http://schemas.microsoft.com/appx/2014/phone/manifest" IgnorableNamespaces="uap mp">
 <Identity Name="Hollowwake.RegistryBehaviorFixture" Publisher="CN=HollowwakeDevelopment" Version="1.0.0.0" ProcessorArchitecture="x64"/>
 <mp:PhoneIdentity PhoneProductId="44c62137-0000-4000-8000-000000000037" PhonePublisherId="00000000-0000-0000-0000-000000000000"/>
 <Properties><DisplayName>Hollowwake registry behavior</DisplayName><PublisherDisplayName>Hollowwake</PublisherDisplayName><Logo>Logo.png</Logo></Properties>
 <Dependencies><TargetDeviceFamily Name="Windows.Universal" MinVersion="10.0.17763.0" MaxVersionTested="10.0.26100.0"/><PackageDependency Name="Microsoft.VCLibs.140.00" MinVersion="14.0.33519.0" Publisher="CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US"/></Dependencies>
 <Resources><Resource Language="en-us"/></Resources>
 <Applications><Application Id="App" Executable="RegistryFixture.exe" EntryPoint="RegistryFixture.App"><uap:VisualElements DisplayName="Registry behavior" Description="Owned storage behavior fixture" BackgroundColor="#111111" Square150x150Logo="Logo.png" Square44x44Logo="Logo.png"/></Application></Applications>
</Package>
'@|Set-Content -Encoding UTF8 "$stage/AppxManifest.xml"
# Only the exact genuine Microsoft runtime already used by Hollowwake.
$dep=Join-Path $env:RUNNER_TEMP 'Microsoft.VCLibs.x64.14.00.appx'
Invoke-WebRequest -UseBasicParsing 'https://content-cdn.neofn.dev/Microsoft.VCLibs.x64.14.00.appx' -OutFile $dep
if((Get-FileHash $dep -Algorithm SHA256).Hash.ToLowerInvariant()-ne '9c17b521f9d690a1f504da5108ed6eec5669eb3a8fd1331eef43e40d84e74283'){throw 'Genuine dependency hash differs'}
$existing=Get-AppxPackage -Name Microsoft.VCLibs.140.00|Where-Object {$_.Architecture-eq 'X64'-and $_.Version-ge [version]'14.0.33519.0'}
if(!$existing){Add-AppxPackage $dep}
$old=Get-AppxPackage -Name $identity;if($old){Remove-AppxPackage $old.PackageFullName}
New-Item -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" -Force|Out-Null
New-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" -Name AllowDevelopmentWithoutDevLicense -PropertyType DWord -Value 1 -Force|Out-Null
Add-AppxPackage -Register "$stage/AppxManifest.xml"
$pkg=Get-AppxPackage -Name $identity;if(!$pkg){throw 'Owned storage fixture not registered'}
Add-Type @'
using System;using System.Runtime.InteropServices;
[ComImport,Guid("2e941141-7f97-4756-ba1d-9decde894a3d"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]interface IActivateRegistryFixture{[PreserveSig]int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)]string id,[MarshalAs(UnmanagedType.LPWStr)]string args,uint options,out uint pid);[PreserveSig]int ActivateForFile(IntPtr x,[MarshalAs(UnmanagedType.LPWStr)]string y,out uint z);[PreserveSig]int ActivateForProtocol(IntPtr x,out uint y);}
public static class ActivateRegistryFixture{public static uint Open(string id){var a=(IActivateRegistryFixture)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")));uint p;Marshal.ThrowExceptionForHR(a.ActivateApplication(id,"",0,out p));return p;}}
'@
$result=Join-Path $env:LOCALAPPDATA ('Packages/'+$pkg.PackageFamilyName+'/LocalState/registry-result.txt')
try{
 for($i=1;$i-le 2;$i++){
  $processId=[ActivateRegistryFixture]::Open($pkg.PackageFamilyName+'!App')
  $deadline=[DateTime]::UtcNow.AddSeconds(40)
  do{Start-Sleep -Milliseconds 500;$lines=@();if(Test-Path $result){$lines=@(Get-Content $result)};if($lines.Count-ge $i){break}}while([DateTime]::UtcNow-lt $deadline)
  if($lines.Count-lt $i){throw 'Actual UWP fixture did not record its storage result'}
  Copy-Item $result "$out/registry-result.txt" -Force
  if($lines[$i-1]-notmatch '^PASS '){throw ('Production registry behavior failed: '+$lines[$i-1])}
  $process=Get-Process -Id $processId -ErrorAction SilentlyContinue
  if($process){if(!$process.WaitForExit(10000)){throw 'First process must terminate before persistence test'}}
 }
 @{result='PASS actual UWP app, production registry implementation, separate-process persisted value and failure semantics';xboxTested=$false;gameExecuted=$false;processes=2}|ConvertTo-Json|Set-Content "$out/result.json"
}finally{Remove-AppxPackage $pkg.PackageFullName -ErrorAction SilentlyContinue}
