param([string]$OutputDirectory)
$ErrorActionPreference='Stop';$package=Get-AppxPackage -Name Hollowwake.NativeClientExperiment
if(!$package){throw 'Actual signed package is not installed'}
Add-Type @'
using System;using System.Runtime.InteropServices;
[ComImport,Guid("2e941141-7f97-4756-ba1d-9decde894a3d"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]interface IProofActivation{[PreserveSig]int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)]string id,[MarshalAs(UnmanagedType.LPWStr)]string args,uint flags,out uint pid);[PreserveSig]int ActivateForFile(IntPtr a,[MarshalAs(UnmanagedType.LPWStr)]string b,out uint c);[PreserveSig]int ActivateForProtocol(IntPtr a,[MarshalAs(UnmanagedType.LPWStr)]string b,out uint c);}
public class ProofActivation{public static uint Launch(string id){var m=(IProofActivation)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")));uint p;Marshal.ThrowExceptionForHR(m.ActivateApplication(id,"--verify-release-integrity",0,out p));return p;}}
'@
$data=Join-Path $env:LOCALAPPDATA ('Packages\'+$package.PackageFamilyName+'\LocalState');$path=Join-Path $data 'complete-release-integrity.json';$log=Join-Path $data 'native-launch.log';$offset=if(Test-Path $log){(Get-Item $log).Length}else{0}
if(Test-Path $path){Remove-Item $path}
$applicationPid=0
try{
 $applicationPid=[ProofActivation]::Launch($package.PackageFamilyName+'!App');$deadline=[DateTime]::UtcNow.AddSeconds(150)
 while(!(Test-Path $path)-and [DateTime]::UtcNow-lt $deadline){if(!(Get-Process -Id $applicationPid -ErrorAction SilentlyContinue)){throw 'Complete-proof app exited before returning its real result'};Start-Sleep -Milliseconds 500}
 $result=Get-Content $path -Raw|ConvertFrom-Json;if($result.hresult-ne 0-or $result.parserHresult-ne 0-or $result.gameExecuted){throw 'Actual complete release verification or parser rejection contract failed'}
 $stream=[IO.File]::Open($log,'Open','Read','ReadWrite');try{$stream.Position=$offset;$reader=[IO.StreamReader]::new($stream);$tail=$reader.ReadToEnd()}finally{$stream.Dispose()}
 if($tail-notmatch '(?m)^NATIVE_DIAGNOSTIC code=934 total=77\r?$'-or $tail-notmatch '(?m)^NATIVE_DIAGNOSTIC code=913 total=77 missing=0\r?$'-or $tail-match 'NATIVE_ENTRY |ATTEMPT_BEGIN'){throw 'Proof did not completely verify the actual package, or unexpectedly attempted game entry'}
 New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
 @{result='PASS real AppContainer HTTPS release proof, all installed metadata digests and every payload block; malformed-proof parser fixtures rejected';packageVersion=$package.Version.ToString();gameExecuted=$false;xboxTested=$false;osContentVerdictReplaced=$false;fullReleaseRouteExecuted=$true}|ConvertTo-Json|Set-Content (Join-Path $OutputDirectory 'complete-release-proof-result.json')
 $tail|Set-Content (Join-Path $OutputDirectory 'complete-release-proof-native.log')
}finally{if($applicationPid){Stop-Process -Id $applicationPid -Force -ErrorAction SilentlyContinue}}
