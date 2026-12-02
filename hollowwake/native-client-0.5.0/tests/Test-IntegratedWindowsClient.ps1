param([Parameter(Mandatory=$true)][string]$OutputDirectory,[Parameter(Mandatory=$true)][string]$PrivateInputLeasePath,[switch]$AttachNativeTrace,[switch]$UseLauncherDownload,[switch]$ProbeMenus,[switch]$ProbeStandaloneMap,[switch]$ProbeLargeViewport,[switch]$ProbeSoloPlayground)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Get-ClientLoginFailure.ps1')
. (Join-Path $PSScriptRoot 'Get-ClientFirstRunAction.ps1')
. (Join-Path $PSScriptRoot 'Test-FreeShopClaims621.ps1')
New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
$OutputDirectory=(Resolve-Path $OutputDirectory).Path
$completedFirstRunActions=@{}
$result=[ordered]@{stage='find-installed-package';windowsTest=$true;xboxTested=$false;launchButtonInvoked=$false;nativeThreadCreated=$false;engineInitializationObserved=$false;frontendMapLoadObserved=$false;originalLobbyObserved=$false;serverMenusVerified=$false;testAccount=$null;failure=$null}
$standaloneConfigPath=$null;$standaloneConfigBefore=$null;$standaloneConfigExisted=$false
$applicationPid=0;$processObserver=$null;$executionTrace=$null;$browser=$null;$data=$null;$gameData=$null;$verifiedData=$false;$attemptStarted=[DateTime]::UtcNow
function SaveResult { $result|ConvertTo-Json -Depth 7|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory 'integrated-windows-result.json') }
function Invoke-IntegratedActivation([string]$AppId){
 for($activationAttempt=1;$activationAttempt-le 2;$activationAttempt++){
  try{return [HwIntegratedActivation]::Launch($AppId)}catch{
   $problem=$_.Exception;$retryable=$false;$codes=@();while($problem){$code=$problem.HResult.ToString('X8');$codes+=('0x'+$code);if($code-eq '80040905'){$retryable=$true};$problem=$problem.InnerException}
   if(!$result.activationFailures){$result.activationFailures=@()};$result.activationFailures+=@{attempt=$activationAttempt;hresults=$codes;time=[DateTime]::UtcNow.ToString('o')};SaveResult
   if(!$retryable-or $activationAttempt-ge 2){throw};Start-Sleep -Milliseconds 1500
  }
 }
}
function Post($path,$body){Invoke-RestMethod -Method Post -Uri ($origin+$path) -WebSession $browser -Headers @{Origin=$origin} -ContentType 'application/json' -Body ($body|ConvertTo-Json -Compress) -TimeoutSec 30}
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Drawing
function Control($id){$e=[Windows.Automation.AutomationElement]::RootElement.FindFirst([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::AutomationIdProperty,$id));if($e-and !$e.Current.IsOffscreen){return $e};return $null}
function InvokeControl($id){$until=[DateTime]::UtcNow.AddSeconds(30);do{$e=Control $id;if($e-and $e.Current.IsEnabled){$e.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke();return};Start-Sleep -Milliseconds 250}while([DateTime]::UtcNow-lt $until);throw "Actual UI control unavailable: $id"}
function Screenshot($name){
 if($name-like 'Windows-actual-client-*'-and $applicationPid){
  # Windows-only observation: raise only the original Fortnite window owned by
  # this test process. This is not an Xbox presentation or controller claim.
  foreach($candidate in [Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children,[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Window))){
   if($candidate.Current.ProcessId-eq $applicationPid-and $candidate.Current.Name.Trim()-eq 'Fortnite'){
    $handle=[IntPtr]$candidate.Current.NativeWindowHandle
    $result.clientWindowRaiseAttempted=$true
    $result.clientWindowRaised=[HwIntegratedPresentation]::Raise($handle,[uint32]$applicationPid)
    $result.clientHasForeground=([HwIntegratedPresentation]::Foreground()-eq $handle)
    $result.windowsActivationClicks=[HwIntegratedPresentation]::ActivationClicks
    break
   }
  }
 }
 $bounds=[Windows.Automation.AutomationElement]::RootElement.Current.BoundingRectangle;$bitmap=[Drawing.Bitmap]::new([int]$bounds.Width,[int]$bounds.Height);$g=[Drawing.Graphics]::FromImage($bitmap);try{$g.CopyFromScreen([int]$bounds.Left,[int]$bounds.Top,0,0,$bitmap.Size);$bitmap.Save((Join-Path $OutputDirectory ($name+'.png')),[Drawing.Imaging.ImageFormat]::Png)}finally{$g.Dispose();$bitmap.Dispose()}}
try{
 $package=Get-AppxPackage -Name 'Hollowwake.NativeClientExperiment'
 if($package){$data=Join-Path $env:LOCALAPPDATA ('Packages\'+$package.PackageFamilyName+'\LocalState');New-Item -ItemType Directory -Force $data|Out-Null;$gameData=Join-Path $data 'GameClean';$result.package=$package.PackageFullName}
 else{$gameData=Join-Path $env:RUNNER_TEMP 'HollowwakeIndependentOriginalData'}
 if($UseLauncherDownload){
  if(!$package){throw 'A real signed private package is required for launcher-download testing'}
  $selected=Get-Content (Join-Path $package.InstallLocation 'ContentPlan621.json') -Raw|ConvertFrom-Json
  $existing=@($selected.files|Where-Object{Test-Path -LiteralPath (Join-Path $gameData $_.path)})
  $result.initialSelectedDataFiles=$existing.Count
  if($existing.Count-ne 0){throw 'Fresh-install download test requires empty selected data; existing files were preserved'}
  $result.sourceAcquisition='actual signed app automatic linked-account downloader'
  $result.operatorPrestageUsed=$false
 }else{
 $result.stage='download-complete-pinned-data';SaveResult
 $vs=& "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
 $csc=Join-Path $vs 'MSBuild\Current\Bin\Roslyn\csc.exe';$services=Join-Path $PSScriptRoot '../App/Services';$stager=Join-Path $env:RUNNER_TEMP 'HollowwakeStageGameData.exe'
 & $csc /nologo /target:exe /langversion:latest /r:System.Net.Http.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /r:System.Web.Extensions.dll "/out:$stager" (Join-Path $PSScriptRoot 'Stage-WindowsGameData.cs') (Join-Path $services 'ContentTransfer.cs') (Join-Path $services 'IndexedContentTransfer.cs') (Join-Path $services 'SequentialContentTransfer.cs')
 if($LASTEXITCODE-ne 0){throw 'Production transfer input stager did not compile'}
 & $stager (Join-Path $PSScriptRoot '../App/ContentPlan621.json') (Join-Path $PSScriptRoot '../App/ContentIndex621.json') $gameData (Join-Path $OutputDirectory 'integrated-windows-data.json') $PrivateInputLeasePath
 if($LASTEXITCODE-ne 0){throw 'Pinned full game-data acquisition failed; no runtime result inferred'}
 $verifiedData=$true
  $result.sourceAcquisition='operator-authorized staging; production app independently verifies existing files'
  $result.operatorPrestageUsed=$true
 }
 $result.stage='verify-installed-private-client';SaveResult
 if(!$package){throw 'Signed private app is not installed; verified original-source comparison can still run independently'}
 $installedPlan=Join-Path $package.InstallLocation 'native-package-manifest.json';$preparedPlan=Join-Path $env:RUNNER_TEMP 'HollowwakePrivatePrepared/GamePayload/native-package-manifest.json'
 if(!(Test-Path $installedPlan)-or !(Test-Path $preparedPlan)-or (Get-FileHash $installedPlan -Algorithm SHA256).Hash-ne (Get-FileHash $preparedPlan -Algorithm SHA256).Hash){throw 'Installed app differs from the current verified private candidate; no account or app launch attempted'}
 $result.stage='create-temporary-normal-account';SaveResult
 $origin='https://hollowwake.jihnjohn10.chatgpt.site';$browser=[Microsoft.PowerShell.Commands.WebRequestSession]::new()
 $suffix=[Guid]::NewGuid().ToString('N').Substring(0,8);$username='hw_win_probe_'+$suffix;$email=$username+'@hollowwake.test';$password=[Guid]::NewGuid().ToString('N')+'!A9'+[Guid]::NewGuid().ToString('N')
 $signup=Post '/api/auth/sign-up/email' @{email=$email;password=$password;name=$username;username=$username};$password=$null
 if(!$signup.user.id){throw 'Temporary normal account registration did not return a user'}
 $result.testAccount=@{id=$signup.user.id;username=$username};$signup=$null
 Add-Type @'
using System;using System.Runtime.InteropServices;
[ComImport,Guid("2e941141-7f97-4756-ba1d-9decde894a3d"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]interface IHwIntegratedActivation{[PreserveSig]int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)]string id,[MarshalAs(UnmanagedType.LPWStr)]string args,uint options,out uint pid);[PreserveSig]int ActivateForFile(IntPtr x,[MarshalAs(UnmanagedType.LPWStr)]string y,out uint z);[PreserveSig]int ActivateForProtocol(IntPtr x,out uint y);}
public class HwIntegratedPresentation{
 [DllImport("user32.dll")]static extern bool IsWindow(IntPtr h);
 [DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);
 [DllImport("user32.dll")]static extern bool SetWindowPos(IntPtr h,IntPtr after,int x,int y,int cx,int cy,uint flags);
 [DllImport("user32.dll")]static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")]public static extern IntPtr GetForegroundWindow();
 [StructLayout(LayoutKind.Sequential)]struct RECT{public int left,top,right,bottom;}
 [StructLayout(LayoutKind.Sequential)]struct POINT{public int x,y;}
 [StructLayout(LayoutKind.Sequential)]struct MOUSEINPUT{public int dx,dy;public uint mouseData,flags,time;public UIntPtr extra;}
 [StructLayout(LayoutKind.Explicit)]struct UNION{[FieldOffset(0)]public MOUSEINPUT mouse;}
 [StructLayout(LayoutKind.Sequential)]struct INPUT{public uint type;public UNION data;}
 [DllImport("user32.dll")]static extern bool GetWindowRect(IntPtr h,out RECT rect);
 [DllImport("user32.dll")]static extern IntPtr WindowFromPoint(POINT point);
 [DllImport("user32.dll")]static extern bool IsChild(IntPtr parent,IntPtr child);
 public static int ActivationClicks=0;
 static bool MouseClick(int x,int y){
  int width=GetSystemMetrics(78),height=GetSystemMetrics(79);if(width<2||height<2)return false;
  INPUT[] inputs=new INPUT[3];
  inputs[0].data.mouse.dx=(int)((x-GetSystemMetrics(76))*65535.0/(width-1));
  inputs[0].data.mouse.dy=(int)((y-GetSystemMetrics(77))*65535.0/(height-1));
  inputs[0].data.mouse.flags=0x0001|0x8000|0x4000;
  inputs[1].data.mouse.flags=0x0002;inputs[2].data.mouse.flags=0x0004;
  return SendInput(3,inputs,Marshal.SizeOf(typeof(INPUT)))==3;
 }
 [DllImport("user32.dll")]static extern bool GetClientRect(IntPtr h,out RECT rect);
 [DllImport("user32.dll")]static extern bool ClientToScreen(IntPtr h,ref POINT p);
 [DllImport("user32.dll")]static extern int GetSystemMetrics(int index);
 [DllImport("user32.dll",SetLastError=true)]static extern uint SendInput(uint count,INPUT[] input,int size);
 public static bool ClickOriginalWindow(IntPtr h,uint process,double x,double y){
  uint owner;RECT rect;POINT point=new POINT();
  if(x<0.05||x>0.95||y<0.05||y>0.95||!IsWindow(h)||GetWindowThreadProcessId(h,out owner)==0||owner!=process||GetForegroundWindow()!=h||!GetClientRect(h,out rect))return false;
  int width=rect.right-rect.left,height=rect.bottom-rect.top;
  if(width<640||height<480||!ClientToScreen(h,ref point))return false;
  int screenWidth=GetSystemMetrics(78),screenHeight=GetSystemMetrics(79);
  if(screenWidth<2||screenHeight<2)return false;
  INPUT[] inputs=new INPUT[3];
  inputs[0].data.mouse.dx=(int)((point.x+width*x-GetSystemMetrics(76))*65535/(screenWidth-1));
  inputs[0].data.mouse.dy=(int)((point.y+height*y-GetSystemMetrics(77))*65535/(screenHeight-1));
  inputs[0].data.mouse.flags=0x0001|0x8000|0x4000;
  inputs[1].data.mouse.flags=0x0002;inputs[2].data.mouse.flags=0x0004;
  return SendInput(3,inputs,Marshal.SizeOf(typeof(INPUT)))==3;
 }
 [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]struct DEVMODE{
  [MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string device;
  public ushort spec,driver,size,extra;public uint fields;
  public int posX,posY;public uint orientation,fixedOutput;
  public short color,duplex,yResolution,ttOption,collate;
  [MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string form;
  public ushort logPixels;public uint bits,width,height,flags,frequency,icmMethod,icmIntent,media,dither,reserved1,reserved2,panningWidth,panningHeight;
 }
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern bool EnumDisplaySettings(string device,int mode,ref DEVMODE value);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern int ChangeDisplaySettings(ref DEVMODE value,uint flags);
 [DllImport("user32.dll")]static extern IntPtr GetWindowLongPtr(IntPtr window,int index);
 [DllImport("user32.dll")]static extern bool AdjustWindowRectEx(ref RECT rect,uint style,bool menu,uint exStyle);
 public static bool PrepareLargeTestDisplay(){
  if(GetSystemMetrics(0)>=1600&&GetSystemMetrics(1)>=1050)return true;
  var mode=new DEVMODE();mode.size=(ushort)Marshal.SizeOf(typeof(DEVMODE));
  if(!EnumDisplaySettings(null,-1,ref mode))return false;
  mode.width=1920;mode.height=1080;mode.fields=0x80000|0x100000;
  return ChangeDisplaySettings(ref mode,0)==0&&GetSystemMetrics(0)>=1600&&GetSystemMetrics(1)>=1050;
 }
 public static bool ResizeOwnedGame(IntPtr h,uint process){
  uint owner;if(!IsWindow(h)||GetWindowThreadProcessId(h,out owner)==0||owner!=process||GetSystemMetrics(0)<1600||GetSystemMetrics(1)<1050)return false;
  RECT r=new RECT{left=0,top=0,right=1280,bottom=960};
  if(!AdjustWindowRectEx(ref r,(uint)GetWindowLongPtr(h,-16).ToInt64(),false,(uint)GetWindowLongPtr(h,-20).ToInt64()))return false;
  if(!SetWindowPos(h,IntPtr.Zero,30,25,r.right-r.left,r.bottom-r.top,0x44))return false;
  RECT client;return GetClientRect(h,out client)&&client.right-client.left==1280&&client.bottom-client.top==960;
 }
 public static IntPtr Foreground(){return GetForegroundWindow();}
 public static bool Raise(IntPtr h,uint process){
  uint owner;if(h==IntPtr.Zero||!IsWindow(h)||GetWindowThreadProcessId(h,out owner)==0||owner!=process)return false;
  bool raised=SetWindowPos(h,new IntPtr(-1),0,0,0,0,0x0043);SetForegroundWindow(h);
  if(raised&&GetForegroundWindow()!=h){
   // An ordinary click on the OWNED original game's blank caption activates
   // it without waiting for Windows' foreground-lock timeout. Never click a
   // background application or assert that activation/input succeeded.
   RECT bounds;if(GetWindowRect(h,out bounds)&&bounds.right-bounds.left>=640&&bounds.bottom-bounds.top>=480){
    POINT point=new POINT{x=(bounds.left+bounds.right)/2,y=bounds.top+5};
    IntPtr hit=WindowFromPoint(point);uint hitOwner;
    if((hit==h||IsChild(h,hit))&&GetWindowThreadProcessId(hit,out hitOwner)!=0&&hitOwner==process&&MouseClick(point.x,point.y))ActivationClicks++;
   }
  }
  return raised;
 }
}
public class HwIntegratedActivation{public static uint Launch(string id){var m=(IHwIntegratedActivation)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")));uint p;Marshal.ThrowExceptionForHR(m.ActivateApplication(id,"",0,out p));return p;}}
'@
 if($ProbeMenus){$result.freeShopProtocol=Test-FreeShopClaims621 $origin $browser;SaveResult}
 if($ProbeStandaloneMap){
  # Isolated original UE configuration experiment, never a published Play mode.
  # No listen URL, network driver, auth bypass or synthetic gameplay is added.
  $standaloneConfigPath=Join-Path $data 'GameClean/6.21/FortniteGame/Saved/Config/WindowsClient/Engine.ini'
  $standaloneConfigExisted=Test-Path -LiteralPath $standaloneConfigPath
  if($standaloneConfigExisted){if((Get-Item -LiteralPath $standaloneConfigPath).Length-gt 1048576){throw 'Own test Engine.ini exceeds bound'};$standaloneConfigBefore=[IO.File]::ReadAllBytes($standaloneConfigPath)}
  New-Item -ItemType Directory -Force (Split-Path $standaloneConfigPath)|Out-Null
  $text=if($standaloneConfigExisted){[IO.File]::ReadAllText($standaloneConfigPath)}else{''}
  $text+="`r`n[/Script/EngineSettings.GameMapsSettings]`r`nGameDefaultMap=/Game/Athena/Maps/Athena_Terrain.Athena_Terrain`r`nGlobalDefaultGameMode=/Game/Athena/Athena_GameMode.Athena_GameMode_C`r`n"
  [IO.File]::WriteAllText($standaloneConfigPath,$text,[Text.UTF8Encoding]::new($false))
  $result.standaloneProbe=@{method='Own test-account Saved Engine.ini GameMapsSettings; original engine configuration';map='/Game/Athena/Maps/Athena_Terrain';gameMode='/Game/Athena/Athena_GameMode.Athena_GameMode_C';externalServerStarted=$false;terrainLoadObserved=$false;playgroundVerified=$false}
 }
 $result.stage='normal-app-activation-and-real-device-link';SaveResult
 $applicationPid=Invoke-IntegratedActivation ($package.PackageFamilyName+'!App');$processObserver=[Diagnostics.Process]::GetProcessById($applicationPid);$null=$processObserver.Handle;$deadline=[DateTime]::UtcNow.AddSeconds(90);$code=$null
 do{$e=Control 'CodeText';if($e){$candidate=$e.Current.Name.Replace(' ','').Replace('-','');if($candidate-match '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$'){$code=$candidate;break}};if(!(Get-Process -Id $applicationPid -ErrorAction SilentlyContinue)){throw 'App exited before device approval'};Start-Sleep -Milliseconds 500}while([DateTime]::UtcNow-lt $deadline)
 if(!$code){throw 'Actual app did not display a current device-link code'}
 $null=Post '/api/link/verify' @{user_code=$code};$null=Post '/api/link/approve' @{user_code=$code};$code=$null
 # Visibility alone occurs before account/startup completion. Respect the same
 # enabled control and completed startup gate required by a real user.
 $startupLog=Join-Path $data 'launcher-startup.log'
 $startupMinutes=if($UseLauncherDownload){40}else{10};$downloadCaptureAt=[DateTime]::UtcNow.AddSeconds(30)
 $deadline=[DateTime]::UtcNow.AddMinutes($startupMinutes);do{
  if($UseLauncherDownload-and [DateTime]::UtcNow-ge $downloadCaptureAt){Screenshot ('Windows-actual-content-download-'+[DateTime]::UtcNow.ToString('HHmmss'));$downloadCaptureAt=[DateTime]::UtcNow.AddMinutes(2)}
  $e=Control 'LaunchButton';$startupText='';if(Test-Path $startupLog){$startupText=Get-Content $startupLog -Raw}
  if($UseLauncherDownload){$duringDownload=Join-Path $data 'managed-launch.log';if((Test-Path $duringDownload)-and (Get-Content $duringDownload -Raw)-match 'CONTENT_FAILED HRESULT=([A-Fa-f0-9]{8})'){throw ('Actual automatic content transfer failed with HRESULT 0x'+$Matches[1]+'; see the original UI capture and content audits')}}
  if($e-and $e.Current.IsEnabled-and $startupText-match 'stage=launcher-ready'){break}
  if(!(Get-Process -Id $applicationPid -ErrorAction SilentlyContinue)){throw 'App exited before account/startup completion'}
  Start-Sleep -Seconds 1
 }while([DateTime]::UtcNow-lt $deadline);if(!$e-or !$e.Current.IsEnabled-or $startupText-notmatch 'stage=launcher-ready'){throw 'Approved device did not complete account/startup before exposing enabled launch controls'}
 $result.stage='production-app-independent-content-verification';SaveResult
 $managed=Join-Path $data 'managed-launch.log';$deadline=[DateTime]::UtcNow.AddMinutes(10);$retried=$false
 do{
  $tail='';if(Test-Path $managed){$tail=Get-Content $managed -Raw}
  if($tail-match 'CONTENT_READY bytes=26449827840 total=139 missing=0'){break}
  $import=Control 'ImportButton';if(!$retried-and $import-and $import.Current.IsEnabled){InvokeControl 'ImportButton';$retried=$true}
  if(!(Get-Process -Id $applicationPid -ErrorAction SilentlyContinue)){throw 'App exited during independent real content verification'}
  Start-Sleep -Seconds 2
 }while([DateTime]::UtcNow-lt $deadline)
 if($tail-notmatch 'CONTENT_READY bytes=26449827840 total=139 missing=0'){throw 'Production app did not verify the complete selected data; game launch not attempted'}
 if($UseLauncherDownload){
  $audit=Get-Content (Join-Path $data 'content-data-audit.txt') -Raw
  $transfer=[regex]::Match($audit,'CONTENT_TRANSFER bytes=([0-9]+) total=([0-9]+)')
  $index=Get-Content (Join-Path $package.InstallLocation 'ContentIndex621.json') -Raw|ConvertFrom-Json
  $minimumNetwork=[long](($index.entries|Measure-Object -Property compressed -Sum).Sum)
  if(!$transfer.Success-or [long]$transfer.Groups[1].Value-lt $minimumNetwork-or $minimumNetwork-le 0){throw 'Fresh signed app did not record the required real content transfer; no game launch attempted'}
  $result.actualAppNetworkBytes=[long]$transfer.Groups[1].Value
  $result.actualAppInstalledDataBytes=26449827840L
  $result.fullInstallerTransferPerformed=$true
  $verifiedData=$true
  @{scope='Actual fresh signed app, real normal account link, automatic authenticated transfer, production per-file SHA256 and independent WinRT file-open verification';build='6.21-CL-4526925';files=139;bytes=26449827840L;networkBytes=$result.actualAppNetworkBytes;initialSelectedDataFiles=0;wholeArchiveHashChecked=$false;operatorPrestageUsed=$false;xboxTested=$false}|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory 'integrated-windows-data.json')
 }
 if($ProbeLargeViewport){$result.largeDisplayAvailable=[HwIntegratedPresentation]::PrepareLargeTestDisplay()}
 Screenshot 'Windows-verified-data-before-real-launch' 
 # Debug attachment changes OS-visible process state. Normal integration runs
 # use no debugger; the narrow trace is explicit opt-in investigation only.
 $result.debuggerRequested=[bool]$AttachNativeTrace;$result.debuggerAttached=$false
 if($AttachNativeTrace){
 $traceExe=Join-Path $env:RUNNER_TEMP 'HWNativeExecutionTrace.exe';$traceLog=Join-Path $OutputDirectory 'native-execution-trace.log'
 if(!(Test-Path $traceExe)){throw 'Internal execution trace was not compiled'}
 $mainPath=Join-Path $package.InstallLocation '6.21/FortniteGame/Binaries/Win64/Fortnite621.imports.private.dll';$mainHash=(Get-FileHash $mainPath -Algorithm SHA256).Hash.ToLowerInvariant()
 $executionTrace=Start-Process -FilePath $traceExe -ArgumentList @([string]$applicationPid,('"'+$package.InstallLocation+'"'),$mainHash,('"'+$traceLog+'"'),'230') -PassThru
 $deadline=[DateTime]::UtcNow.AddSeconds(15)
 do{if(Test-Path $traceLog){$traceText=Get-Content $traceLog -Raw;if($traceText-match '"event":"attached"'){break}};$executionTrace.Refresh();if($executionTrace.HasExited){break};Start-Sleep -Milliseconds 100}while([DateTime]::UtcNow-lt $deadline)
 $result.debuggerAttached=[bool]($traceText-match '"event":"attached"')
 if(!$result.debuggerAttached){$result.traceFailure='Windows debugger could not attach; inspect native-execution-trace.log. No guest behavior was inferred.'}
 }
 $result.stage='invoke-actual-launch-button';SaveResult
 if($ProbeSoloPlayground){InvokeControl 'SoloPlaygroundButton';$result.soloProbe=@{method='production opt-in launcher action; original login then native game-thread local travel';normalLoginObserved=$false;travelRequestIssued=$false;travelRequestReturned=$false;terrainLoadObserved=$false;playerSpawnVerified=$false;movementVerified=$false;playgroundVerified=$false;networkListenerStarted=$false;matchmakingEnabled=$false}}else{InvokeControl 'LaunchButton'};$result.launchButtonInvoked=$true;$result.launchedAt=[DateTime]::UtcNow.ToString('o');SaveResult
 $menuIndex=0;$menuNextTick=18;$menuPending=$null;$largeResizeAttempted=$false;$menuPlan=if($ProbeLargeViewport){@(@{id='item-shop';x=0.63},@{id='locker';x=0.555})}else{@(@{id='locker';x=0.555},@{id='item-shop';x=0.63},@{id='battle-pass';x=0.31},@{id='challenges';x=0.403},@{id='career';x=0.705},@{id='lobby-return';x=0.23})}
 $native=Join-Path $data 'native-launch.log';$observations=@();$deadline=[DateTime]::UtcNow.AddMinutes($(if($ProbeLargeViewport){7}else{5}));$tick=0
 do{
  Start-Sleep -Seconds 5;$tick++
  $alive=[bool](Get-Process -Id $applicationPid -ErrorAction SilentlyContinue)
  $nativeText='';if(Test-Path $native){$nativeText=Get-Content $native -Raw}
  if($nativeText-match 'NATIVE_THREAD original entry is OS start address'){$result.nativeThreadCreated=$true}
  if($nativeText-match '(?m)^NATIVE_STARTUP handoff=(export-callback|os-entry) thread=[0-9]+ stackReserve=1048576;'){$result.nativeThreadCreated=$true;$result.nativeHandoff=$Matches[1]}
  if($ProbeSoloPlayground){
   if($nativeText-match 'SOLO621 normal-login-and-frontend-observed'){$result.soloProbe.normalLoginObserved=$true}
   if($nativeText-match 'SOLO621 issuing-original-local-map-travel'){$result.soloProbe.travelRequestIssued=$true}
   if($nativeText-match 'SOLO621 original-travel-request-returned'){$result.soloProbe.travelRequestReturned=$true}
   $blocked=[regex]::Match($nativeText,'SOLO621 (?:blocked=|PREPARE_FAILED )([^\r\n]{1,400})')
   if($blocked.Success){$result.stage='solo-native-travel-blocked';$result.firstFailedOperation=$blocked.Groups[1].Value;$result.failure='Integrated solo adapter refused execution; see exact validation failure.';Screenshot 'Windows-solo-adapter-blocked';break}
  }
  $managedNow='';if(Test-Path $managed){$managedNow=Get-Content $managed -Raw}
  $nativeReturns=[regex]::Matches($managedNow,'Native loading returned (-?\d+)\.')
  if($nativeReturns.Count){$nativeReturn=[int]$nativeReturns[$nativeReturns.Count-1].Groups[1].Value;$result.nativeReturnCode=$nativeReturn;$result.nativeReturnCodeHex=('0x'+$nativeReturn.ToString('X8'));if($nativeReturn-lt 0){$result.stage='actual-native-launch-returned-error';$result.failure=('Actual native startup returned '+$result.nativeReturnCodeHex+'; original entry and lobby are not established.');Screenshot 'Windows-native-launch-returned-error';break}}

  # Stop only after the actual client reports auth failure AND returns to its
  # unauthenticated sign-in flow. Preserve the first bounded protocol error;
  # no request headers, bodies or tokens enter the result JSON.
  $gameLogRoot=Join-Path $data 'GameClean/6.21/FortniteGame/Saved/Logs'
  if(Test-Path -LiteralPath $gameLogRoot){
   $latestGame=Get-ChildItem -LiteralPath $gameLogRoot -File -Filter '*.log'|Where-Object{$_.LastWriteTimeUtc-ge $attemptStarted-and $_.Length-le 4194304-and !($_.Attributes-band [IO.FileAttributes]::ReparsePoint)}|Sort-Object LastWriteTimeUtc -Descending|Select-Object -First 1
   if($latestGame){
    $probe='';try{$probe=Get-Content -LiteralPath $latestGame.FullName -Raw}catch{}
    # Preserve genuine milestones while observed. A later bounded log tail can
    # lose startup markers when software-renderer hitch diagnostics grow.
    # Neither these markers nor thread creation asserts a visible lobby.
    if($probe-match 'LogInit: Display: Game Engine Initialized\.'){$result.engineInitializationObserved=$true}
    if($probe-match 'LogLoad: Took [0-9.]+ seconds to LoadMap\(/Game/Maps/Frontend\)'){$result.frontendMapLoadObserved=$true}
    if($ProbeSoloPlayground){
     if($probe-match 'LogLoad: Took [0-9.]+ seconds to LoadMap\(/Game/Athena/Maps/Athena_Terrain'){$result.soloProbe.terrainLoadObserved=$true}
     $spawnFailure=[regex]::Match($probe,'(?:Login failed:|Couldn.t spawn player:) ([A-Za-z0-9_.-]{1,120})')
     if($spawnFailure.Success){$result.soloProbe.firstSpawnFailure=$spawnFailure.Groups[1].Value;$result.firstFailedOperation='original local-player Login/spawn: '+$spawnFailure.Groups[1].Value}
    }
    if($ProbeStandaloneMap-and $probe-match 'LogLoad: Took [0-9.]+ seconds to LoadMap\(/Game/Athena/Maps/Athena_Terrain'){$result.standaloneProbe.terrainLoadObserved=$true}
    $observedStates=[regex]::Matches($probe,'SetUIState\] states from: [A-Za-z0-9_]+ to ([A-Za-z0-9_]+)')
    if($observedStates.Count){$result.originalUIStateObserved=$observedStates[$observedStates.Count-1].Groups[1].Value}

    # Interact only with the fresh test account's original first-run UI.
    # These are ordinary Windows inputs, never an account/check bypass or an
    # Xbox-controller claim. Preserve a capture before every attempted action.
    $action=Get-ClientFirstRunAction $probe $completedFirstRunActions
    if($action){
     Screenshot ('Windows-actual-client-before-'+$action.id)
     foreach($window in [Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children,[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Window))){
      if($window.Current.ProcessId-eq $applicationPid-and $window.Current.Name.Trim()-eq 'Fortnite'){
       $sent=[HwIntegratedPresentation]::ClickOriginalWindow([IntPtr]$window.Current.NativeWindowHandle,[uint32]$applicationPid,$action.x,$action.y)
       if($sent){$completedFirstRunActions[$action.id]=$true;if(!$result.windowsInputActions){$result.windowsInputActions=@()};$result.windowsInputActions+=@{action=$action.id;time=[DateTime]::UtcNow.ToString('o');scope='ordinary input to owned original Windows game window; Xbox untested'};Write-Host ('ORIGINAL_UI_INPUT '+$action.id);Screenshot ('Windows-actual-client-after-'+$action.id)}
       break
      }
     }
    }
    if($ProbeMenus-and $result.originalUIStateObserved-eq 'FrontEnd'-and $tick-ge $menuNextTick){
     $pauseMenu=$false
     if($menuPending){
      Screenshot ('Windows-actual-client-menu-'+$menuPending)
      if($ProbeLargeViewport-and $menuPending-eq 'locker'-and !$largeResizeAttempted){
       $largeResizeAttempted=$true
       foreach($candidate in [Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children,[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Window))){
        if($candidate.Current.ProcessId-eq $applicationPid-and $candidate.Current.Name.Trim()-eq 'Fortnite'){$result.largeGameWindowResized=[HwIntegratedPresentation]::ResizeOwnedGame([IntPtr]$candidate.Current.NativeWindowHandle,[uint32]$applicationPid);break}
       }
       $menuPending='locker-resize-observed';$pauseMenu=$true
      }else{$menuPending=$null}
     }
     if(!$pauseMenu-and $menuIndex-lt $menuPlan.Count){
      $menu=$menuPlan[$menuIndex]
      Screenshot ('Windows-actual-client-before-menu-'+$menu.id)
      foreach($window in [Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children,[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Window))){
       if($window.Current.ProcessId-eq $applicationPid-and $window.Current.Name.Trim()-eq 'Fortnite'){
        $sent=[HwIntegratedPresentation]::ClickOriginalWindow([IntPtr]$window.Current.NativeWindowHandle,[uint32]$applicationPid,$menu.x,0.0633)
        if(!$result.menuInputs){$result.menuInputs=@()};$result.menuInputs+=@{tab=$menu.id;inputDelivered=$sent;panelVerified=$false;time=[DateTime]::UtcNow.ToString('o')}
        if($sent){$menuPending=$menu.id;$menuIndex++};break
       }
      }
     }
     if($ProbeLargeViewport-and $menuIndex-ge $menuPlan.Count-and !$menuPending){$result.menuCaptureSequenceCompleted=$true;break}
     $menuNextTick=$tick+4
    }
    $loginFailure=Get-ClientLoginFailure $probe
    if($loginFailure){foreach($key in $loginFailure.Keys){$result[$key]=$loginFailure[$key]};Screenshot ('Windows-actual-client-login-failed-'+$tick);break}
    if($probe-match '(?:Client auth request failed\.|UpdateFailure_PatchCheck)'-and $probe-match '(?:No Autologin|Pushing SignInWidget_)'){
     $result.stage='actual-client-authentication-failed';$result.fortniteAuthenticationObserved=$false;$result.firstFailedOperation='POST /account/api/oauth/token'
     if($probe-notmatch 'Client auth request failed\.'-and $probe-match 'UpdateFailure_PatchCheck'){$result.stage='actual-client-prelogin-update-failed';$result.firstFailedOperation='GET /fortnite/api/v2/versioncheck/Windows'}
     $protocolError=[regex]::Match($probe,'ErrorCode=(errors\.[a-zA-Z0-9_.-]{1,120})(?:,|\s)')
     if($protocolError.Success){$result.firstAuthErrorCode=$protocolError.Groups[1].Value}
     $httpError=[regex]::Match($probe,'Invalid response\.[^\r\n]*\bcode=([1-5][0-9]{2})\s')
     if($httpError.Success){$result.firstAuthHttpStatus=[int]$httpError.Groups[1].Value}
     $result.failure='Original Fortnite client reported authentication failure and returned to unauthenticated sign-in; no authenticated lobby observed.'
     Screenshot ('Windows-actual-client-authentication-failed-'+$tick);break
    }
   }
  }

  if($tick-in @(2,4,6,8,10,12,18,24,30,36,48,60)-or !$alive){Screenshot ('Windows-actual-client-after-launch-'+$tick)}
  $dialogs=[Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children,[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Window))
  $titles=@();foreach($dialog in $dialogs){$title=$dialog.Current.Name;if($title-match 'Fortnite|Error|Message|Hollowwake'){$texts=$dialog.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Text));$body=@();foreach($textControl in $texts){if($textControl.Current.Name.Length-lt 1000){$body+=$textControl.Current.Name}};$body=@($body|ForEach-Object{$_-replace '(?i)(-AUTH_PASSWORD=)[^\s]+','$1[REDACTED]'-replace '(?<![A-Za-z0-9_-])[A-Za-z0-9_-]{43}(?![A-Za-z0-9_-])','[REDACTED]'});$titles+=@{title=$title;text=$body};if(($body-join ' ')-match 'Failed to open descriptor file'){ $result.firstEngineError=($body-join ' ');$result.originalEngineStartupObserved=$true }}}
  $observations+=@{seconds=$tick*5;alive=$alive;windowTitles=$titles}
  if($result.firstEngineError){Screenshot 'Windows-original-client-engine-error';$result.stage='actual-client-engine-error';$result.failure=$result.firstEngineError;break}
  if(!$alive){
   $result.stage='actual-client-process-exited'
   try{$result.processExitCode=$processObserver.ExitCode;$result.processExitCodeHex=('0x'+$processObserver.ExitCode.ToString('X8'))}catch{$result.processExitCodeUnavailable=$_.Exception.GetType().Name}
   $result.failure='Actual client process exited during observation; this does not establish a loading screen or lobby.'
   break
  }
 }while([DateTime]::UtcNow-lt $deadline)
 $result.observations=$observations
 if(!$result.failure-and !$result.nativeThreadCreated){$result.stage='actual-client-entry-not-observed';$result.failure='Actual original entry thread was not observed; surviving launcher UI is not client startup.'}
 if($result.stage-eq 'invoke-actual-launch-button'){$result.stage='actual-client-observation-complete'}
 # No screenshot classifier or successful helper build asserts a lobby/menu connection.
 $result.scope='Real signed app, complete verified data, approved normal account, actual launch action. Native thread creation alone is not proof of a loading screen or lobby.'
}catch{
 $result.failure=$_.Exception.Message;Write-Host ('INTEGRATED FAILURE stage='+$result.stage+' reason='+$result.failure)
 if($processObserver){try{if($processObserver.HasExited){$result.processExitCode=$processObserver.ExitCode;$result.processExitCodeHex=('0x'+$processObserver.ExitCode.ToString('X8'))}}catch{}}
 if($applicationPid){try{Screenshot 'Windows-actual-test-failure'}catch{}}
}finally{
 Remove-Item $PrivateInputLeasePath -ErrorAction SilentlyContinue
 if($data){foreach($name in @('native-launch.log','managed-launch.log','launcher-startup.log','content-data-audit.txt','content-space-audit.txt','content-location.txt','client-missing-imports.txt')){$path=Join-Path $data $name;if(Test-Path $path){$text=Get-Content $path -Raw;$text=$text-replace '(?i)(-AUTH_PASSWORD=)[^\s]+','$1[REDACTED]';$text|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory ('integrated-'+$name))}}}
 if($data){try{& (Join-Path $PSScriptRoot 'Collect-GameLogs.ps1') -OutputDirectory $OutputDirectory -Since $attemptStarted -Roots @{mapped=(Join-Path $data 'GameClean/6.21/FortniteGame/Saved/Logs');packageLocal=(Join-Path (Split-Path $data) 'LocalCache/Local/FortniteGame/Saved/Logs');packageRoaming=(Join-Path (Split-Path $data) 'LocalCache/Roaming/FortniteGame/Saved/Logs');windowsLocal=(Join-Path $env:LOCALAPPDATA 'FortniteGame/Saved/Logs')}}catch{Write-Host ('Actual game-log collection failed: '+$_.Exception.GetType().Name)}}
 # Exact failed file paths are private evidence, never part of the public log copies above.
 if($data-and $env:RUNNER_TEMP){$file=Join-Path $data 'private-filesystem-errors.jsonl';if(Test-Path -LiteralPath $file -PathType Leaf){$info=Get-Item -LiteralPath $file;if($info.Length-le 8388608-and !($info.Attributes-band [IO.FileAttributes]::ReparsePoint)){$privateRoot=Join-Path $env:RUNNER_TEMP 'HollowwakePrivateCrashEvidence';New-Item -ItemType Directory -Force $privateRoot|Out-Null;Copy-Item -LiteralPath $file -Destination (Join-Path $privateRoot 'filesystem-errors.jsonl')}}}
 if($data){try{& (Join-Path $PSScriptRoot 'Collect-GameCrashContext.ps1') -CrashRoot (Join-Path $data 'GameClean/6.21/FortniteGame/Saved/Crashes') -OutputDirectory $OutputDirectory -Since $attemptStarted}catch{Write-Host ('Crash-code context export failed: '+$_.Exception.GetType().Name)}}
 # These are actual game-log milestones, separate from creating a thread or
 # observing a window. Neither marker establishes visible menus or a lobby.
 foreach($engineLog in (Get-ChildItem -LiteralPath $OutputDirectory -File -Filter 'game-log-mapped-*.log')){
  $engineText=Get-Content -LiteralPath $engineLog.FullName -Raw
  $loginFailure=Get-ClientLoginFailure $engineText
  if($loginFailure){foreach($key in $loginFailure.Keys){$result[$key]=$loginFailure[$key]}}
  # A service-policy shutdown is not a native crash. Preserve the exact
  # observed title enumeration failure even if the process already exited.
  if($engineText-match 'EnumerateFiles request failed\.'-and $engineText-match 'UpdateFailure_HotfixCheck'){
   $result.stage='actual-client-prelogin-title-files-failed';$result.firstFailedOperation='GET /fortnite/api/cloudstorage/system';$result.fortniteAuthenticationObserved=$false
   $titleError=[regex]::Match($engineText,'ErrorCode=(errors\.[a-zA-Z0-9_.-]{1,120})(?:,|\s)');if($titleError.Success){$result.firstServiceErrorCode=$titleError.Groups[1].Value}
   $titleStatus=[regex]::Match($engineText,'Invalid response\.[^\r\n]*\bcode=([1-5][0-9]{2})\s');if($titleStatus.Success){$result.firstServiceHttpStatus=[int]$titleStatus.Groups[1].Value}
   $result.failure='Original client title enumeration failed and its hotfix check blocked startup; no authenticated lobby observed.'
  }
  if($engineText-match 'Could not resolve host: (account-public-service-[a-z0-9-]+\.(?:ol|ak)\.epicgames\.com)'){
   $result.firstFailedServiceHost=$Matches[1];$result.firstFailedOperation='POST /account/api/oauth/token'
   $result.fortniteAuthenticationObserved=$false;$result.clientAuthFailure='Original account-service DNS request failed; Hollowwake authentication was not reached'
   if(!$result.failure){$result.stage='actual-client-authentication-failed';$result.failure=$result.clientAuthFailure}
  }
  if($engineText-match '(?m)LogOnlineIdentity:\s*(?:Warning:\s*)?OSS:\s*Client auth request failed\.'){
   $result.fortniteAuthenticationObserved=$false
   if(!$result.firstFailedOperation){$result.firstFailedOperation='POST /account/api/oauth/token'}
   if(!$result.failure){$result.stage='actual-client-authentication-failed';$result.failure='Original Fortnite client reported an authentication request failure; engine initialization is not authenticated lobby success.'}
  }
  if($engineText-match 'UpdateFailure_PatchCheck'-and $engineText-match '(?:No Autologin|Pushing SignInWidget_)'-and !$result.failure){
   $result.stage='actual-client-prelogin-update-failed';$result.firstFailedOperation='GET /fortnite/api/v2/versioncheck/Windows';$result.fortniteAuthenticationObserved=$false
   $protocolError=[regex]::Match($engineText,'ErrorCode=(errors\.[a-zA-Z0-9_.-]{1,120})(?:,|\s)');if($protocolError.Success){$result.firstAuthErrorCode=$protocolError.Groups[1].Value}
   $httpError=[regex]::Match($engineText,'Invalid response\.[^\r\n]*\bcode=([1-5][0-9]{2})\s');if($httpError.Success){$result.firstAuthHttpStatus=[int]$httpError.Groups[1].Value}
   $result.failure='Original client update check failed and blocked autologin; engine initialization is not authenticated lobby success.'
  }
  if($engineText-match 'Requesting close: app environment code 4'){
   $result.applicationEnvironmentCode=4;$result.missingCompatibleLauncherHandoff=$true;$result.originalClientRequestedClose=$true
   if(!$result.firstFailedOperation-or $result.stage-eq 'actual-client-process-exited'){
    $result.stage='actual-client-launch-environment-rejected';$result.firstFailedOperation='original UAC launcher environment validation';$result.fortniteAuthenticationObserved=$false
    $result.failure='Original client rejected the launch environment (MissingLauncher, code 4) and requested shutdown; no player login or authenticated lobby observed.'
   }
  }
  if($engineText-match 'LogInit: Display: Game Engine Initialized\.'){$result.engineInitializationObserved=$true}
  if($engineText-match 'LogLoad: Took [0-9.]+ seconds to LoadMap\(/Game/Maps/Frontend\)'){$result.frontendMapLoadObserved=$true}
  $uiStates=[regex]::Matches($engineText,'SetUIState\] states from: [A-Za-z0-9_]+ to ([A-Za-z0-9_]+)')
  if($uiStates.Count){$result.originalUIStateObserved=$uiStates[$uiStates.Count-1].Groups[1].Value}
  if(!$result.failure-and $result.originalUIStateObserved-eq 'Login'-and $engineText-match 'No Autologin'-and $engineText-match 'Pushing SignInWidget_'){
   $result.stage='actual-client-player-login-not-observed';$result.firstFailedOperation='original client automatic login';$result.fortniteAuthenticationObserved=$false
   $result.failure='Original client remained in its unauthenticated Login state after reporting No Autologin; no authenticated lobby observed.'
  }
 }
 if(!$result.failure-and !$result.engineInitializationObserved){$result.stage='actual-engine-initialization-not-observed';$result.failure='Original game engine initialization was not observed in the actual game logs.'}
 if(!$result.failure-and !$result.originalLobbyObserved){
  $result.stage='actual-client-needs-lobby-evidence-review'
  $result.failure='Original engine survived, but an authenticated original lobby has not been established. Review actual game logs and captures before any release claim.'
  $result.goalRequiresEvidenceReview=$true
 }
 if($data-and $package-and $result.launchButtonInvoked){
  try{& (Join-Path $PSScriptRoot 'Test-InstalledMetadataEvidence.ps1') -InstalledRoot $package.InstallLocation -NativeLog (Join-Path $data 'native-launch.log') -OutputPath (Join-Path $OutputDirectory 'installed-metadata-evidence.json');$result.packageMetadataCollected=$true}
  catch{$result.packageMetadataCollected=$false;$result.metadataEvidenceFailure='Installed signing-metadata evidence did not match independent Windows reads';if(!$result.failure){$result.failure=$result.metadataEvidenceFailure}}
 }
 # Revoke only this temporary account's linked sessions, never another user's.
 if($browser-and $result.testAccount){try{$devices=Invoke-RestMethod -Uri ($origin+'/api/devices') -WebSession $browser -TimeoutSec 30;foreach($device in $devices.devices){$null=Post '/api/devices/revoke' @{id=$device.id}};$null=Post '/api/auth/sign-out' @{}}catch{Write-Host 'Temporary test-session cleanup could not complete; no credential was exported'}}
 if($applicationPid){Stop-Process -Id $applicationPid -Force -ErrorAction SilentlyContinue}
 if($executionTrace){if(!$executionTrace.WaitForExit(10000)){$result.traceFailure='Internal debugger did not exit after app cleanup';Stop-Process -Id $executionTrace.Id -Force -ErrorAction SilentlyContinue};$executionTrace.Dispose()}
 if($standaloneConfigPath){try{if($standaloneConfigExisted){[IO.File]::WriteAllBytes($standaloneConfigPath,$standaloneConfigBefore)}else{Remove-Item -LiteralPath $standaloneConfigPath -ErrorAction SilentlyContinue};$result.standaloneProbe.originalConfigRestored=$true}catch{$result.standaloneProbe.originalConfigRestored=$false}}
 if($processObserver){$processObserver.Dispose()}
 SaveResult
}
# An unchanged, deliberately offline original cannot test a Hollowwake OAuth DNS failure.
$runtimeComparisonNeeded=$result.nativeThreadCreated-and $result.stage-in @('actual-client-process-exited','actual-client-engine-error','actual-engine-initialization-not-observed')
if($verifiedData-and $runtimeComparisonNeeded){& (Join-Path $PSScriptRoot 'Test-OriginalSourceWithData.ps1') -GameData $gameData -OutputDirectory $OutputDirectory;& (Join-Path $PSScriptRoot 'Test-OriginalSourceWithData.ps1') -GameData $gameData -OutputDirectory $OutputDirectory -Variant normalized}
if($result.failure){exit 1}
