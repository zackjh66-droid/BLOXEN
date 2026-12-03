using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Windows.ApplicationModel;
using Windows.Data.Json;
using Windows.Foundation.Metadata;
using Windows.Storage;

namespace Hollowwake.Services {
 public static class Xbox622Launch {
  const string Image="6.22/FortniteGame/Binaries/XboxOne/FortniteClient-XboxOne-Shipping.exe";
  public static bool IsInstalled {get{return File.Exists(Path.Combine(Package.Current.InstalledLocation.Path,"native622-package.json"));}}
  public static async Task AuditCode(IProgress<string> progress,CancellationToken token){
   var package=Package.Current;var id=package.Id;
   if(id.Name!="Hollowwake.NativeClientExperiment"||id.Publisher!="CN=HollowwakeDevelopment"||id.FamilyName!="Hollowwake.NativeClientExperiment_hhk4xxjdv8gbt"||id.Architecture!=Windows.System.ProcessorArchitecture.X64||!package.Status.VerifyIsOK()||(package.SignatureKind!=PackageSignatureKind.Developer&&package.SignatureKind!=PackageSignatureKind.Enterprise&&package.SignatureKind!=PackageSignatureKind.Store))throw new IOException("Registered signed native Xbox package status/identity is invalid.");
   string installed=Package.Current.InstalledLocation.Path;
   var doc=JsonObject.Parse(File.ReadAllText(Path.Combine(installed,"native622-package.json")));
   if(doc.GetNamedNumber("schema")!=1||doc.GetNamedString("build")!=Xbox622ContentDownload.Build||doc.GetNamedString("activationId")!="Native622"||doc.GetNamedString("image")!=Image)throw new IOException("Native Xbox installed code profile differs.");
   var expected=new HashSet<string>(new[]{Image,"HWKX622.dll","GameChat2.dll","Microsoft.Xbox.Services.dll","HWCP140.dll","HWVC140.dll","HWCC140.dll","HWRT140.dll"},StringComparer.Ordinal);
   var records=new List<ContentFile>();
   foreach(var value in doc.GetNamedArray("files")){var f=value.GetObject();string path=f.GetNamedString("path");double bytes=f.GetNamedNumber("bytes");string sha=f.GetNamedString("sha256");if(!expected.Remove(path)||!ContentPlan.Hash(sha)||bytes<1||bytes!=Math.Floor(bytes)||bytes>1024L*1024*1024)throw new IOException("Native Xbox installed code inventory differs.");records.Add(new ContentFile{Path=path,Bytes=checked((long)bytes),Sha256=sha});}
   if(expected.Count!=0||records.Count!=8)throw new IOException("Native Xbox required packaged code is absent.");
   await Task.Run(async()=>{int done=0;foreach(var record in records){token.ThrowIfCancellationRequested();var path=Path.Combine(installed,record.Path.Replace('/',Path.DirectorySeparatorChar));if(!await ContentTransfer.Matches(path,record.Bytes,record.Sha256,token))throw new IOException("Installed native Xbox code missing or changed: "+Path.GetFileName(record.Path));progress?.Report("Native Xbox code "+(++done)+" / 8 verified");}});
   progress?.Report("Native Xbox executable and seven packaged game/bridge/runtime DLLs verified. OS runtime availability remains untested.");
  }
  static void PrepareConfig(Uri origin){
   if(origin.Scheme!="https"||origin.Host!="hollowwake.jihnjohn10.chatgpt.site"||!origin.IsDefaultPort||origin.AbsolutePath!="/"||origin.Query.Length!=0||origin.UserInfo.Length!=0||origin.Fragment.Length!=0)throw new IOException("Native Xbox backend origin rejected.");
   var config=Path.Combine(Xbox622ContentDownload.Root,"GameClean","6.22","FortniteGame","Saved","Config","XboxOne");Directory.CreateDirectory(config);
   // A separate file supplied to the original native Engine.ini loader. This
   // neither disables PAK validation nor pretends Xbox Live authentication ran.
   var ini=Path.Combine(config,"Engine.ini");string text=File.Exists(ini)?File.ReadAllText(ini):"";
   const string begin="; BEGIN HOLLOWWAKE NATIVE622 MCP\n",end="; END HOLLOWWAKE NATIVE622 MCP\n";
   int start=text.IndexOf(begin,StringComparison.Ordinal);if(start>=0){int stop=text.IndexOf(end,start,StringComparison.Ordinal);if(stop<0||text.IndexOf(begin,start+begin.Length,StringComparison.Ordinal)>=0)throw new IOException("Native Xbox managed service configuration is malformed.");text=text.Remove(start,stop+end.Length-start);}
   if(text.Length>1024*1024||text.IndexOf('\0')>=0)throw new IOException("Native Xbox Engine.ini is invalid.");
   var managed=new StringBuilder(begin);
   foreach(var service in new[]{"BaseServiceMcp","AccountServiceMcp","GameServiceMcp","OnlineFriendsMcp","OnlineServiceAvailabilityMcp","OnlineGameAccessMcp","OnlineEulaServiceMcp","OnlineEntitlementsMcp","OnlineUserCloudMcp","OnlineTitleFileMcp","OnlineUsersMcp","OnlineAccountMappingMcp","OnlineBuildInfoMcpV2","OnlineIdentityMcp","OnlineConnectionStatusMcp","OnlineWaitingRoomMcp"})foreach(var suffix in new[]{""," Fortnite"," Prod"," Fortnite Prod"})managed.Append("[OnlineSubsystemMcp.").Append(service).Append(suffix).Append("]\nProtocol=https\nDomain=").Append(origin.Host).Append("/client622\n!AltDomains=ClearArray\nAltDomains=").Append(origin.Host).Append("/client622\n");
   if(File.Exists(ini)&&!File.Exists(ini+".before-hollowwake"))File.Copy(ini,ini+".before-hollowwake");
   File.WriteAllText(ini,text.TrimEnd() +"\n"+managed.ToString()+end,new UTF8Encoding(false));
  }
  static void ActivationEvent(string name,int code,int? error=null){
   File.AppendAllText(Path.Combine(Xbox622ContentDownload.Root,"native-activation.log"),name+" code="+code+(error.HasValue?" HRESULT="+error.Value.ToString("X8"):"")+"\n");
  }
  static async Task<bool> Activate(CancellationToken token){
   var package=Package.Current;string target=package.Id.FamilyName+"!Native622";
   // Xbox activation is associated with a genuine signed-in console user.
   // This is separate from the linked Hollowwake account and never substitutes
   // an Epic/Xbox Live service identity or records the user's identifiers.
   if(ApiInformation.IsMethodPresent("Windows.ApplicationModel.Core.AppListEntry","LaunchForUserAsync")&&ApiInformation.IsMethodPresent("Windows.System.User","GetDefault")){
    var user=Windows.System.User.GetDefault();
    if(user==null||user.AuthenticationStatus==Windows.System.UserAuthenticationStatus.Unauthenticated){
     Windows.System.User found=null;int count=0;
     foreach(var candidate in await Windows.System.User.FindAllAsync(Windows.System.UserType.LocalUser))if(candidate.AuthenticationStatus!=Windows.System.UserAuthenticationStatus.Unauthenticated){found=candidate;count++;}
     if(count==1)user=found;
    }
    if(user==null||user.AuthenticationStatus==Windows.System.UserAuthenticationStatus.Unauthenticated)throw new IOException("Xbox did not provide an authenticated console user for activation. Keep your Hollowwake account linked and sign into a console profile in Dev Home.");
    foreach(var app in await package.GetAppListEntriesAsync())if(app.AppUserModelId==target){
     token.ThrowIfCancellationRequested();ActivationEvent("NATIVE622_ACTIVATION_STAGE",75);
     bool accepted=await app.LaunchForUserAsync(user);
     if(!accepted){ActivationEvent("NATIVE622_ACTIVATION_BOOL_FALSE",75);throw new IOException("Xbox rejected native activation for the authenticated console user. No game entry is established.");}
     ActivationEvent("NATIVE622_ACTIVATION_ACCEPTED",80);return true;
    }
    throw new IOException("Native Xbox client application is not registered in this package.");
   }
   // Restrict inspection/activation to our own package. This does not request
   // access to other apps, create Xbox title entitlement or load a system DLL.
   if(ApiInformation.IsMethodPresent("Windows.System.AppDiagnosticInfo","RequestInfoForPackageAsync")&&ApiInformation.IsMethodPresent("Windows.System.AppDiagnosticInfo","LaunchAsync")){
    ActivationEvent("NATIVE622_ACTIVATION_STAGE",60);
    foreach(var app in await Windows.System.AppDiagnosticInfo.RequestInfoForPackageAsync(package.Id.FamilyName)){
     if(app.AppInfo.AppUserModelId!=target)continue;
     token.ThrowIfCancellationRequested();ActivationEvent("NATIVE622_ACTIVATION_STAGE",70);
     // Launch exactly once. Unlike AppListEntry's boolean, this result can
     // preserve the actual OS activation error. Never retry a rejected launch.
     var result=await app.LaunchAsync();
     if(result.ExtendedError!=null){ActivationEvent("NATIVE622_ACTIVATION_OS_ERROR",70,result.ExtendedError.HResult);throw result.ExtendedError;}
     if(result.AppResourceGroupInfo==null){ActivationEvent("NATIVE622_ACTIVATION_NO_RESULT",70);throw new IOException("Xbox returned neither an activated native instance nor an extended error. Fortnite execution is not established.");}
     ActivationEvent("NATIVE622_ACTIVATION_ACCEPTED",80);return true;
    }
   }
   ActivationEvent("NATIVE622_ACTIVATION_STAGE",61);
   foreach(var app in await package.GetAppListEntriesAsync())if(app.AppUserModelId==target){
    token.ThrowIfCancellationRequested();ActivationEvent("NATIVE622_ACTIVATION_STAGE",71);
    bool accepted=await app.LaunchAsync();
    if(!accepted){ActivationEvent("NATIVE622_ACTIVATION_BOOL_FALSE",71);throw new IOException("Xbox returned false from native application activation. This API supplied no OS failure code; Fortnite entry is unverified.");}
    ActivationEvent("NATIVE622_ACTIVATION_ACCEPTED",80);return true;
   }
   ActivationEvent("NATIVE622_ACTIVATION_NOT_REGISTERED",61);
   throw new IOException("Native Xbox client application is not registered in this package.");
  }
  public static async Task<bool> Launch(ApiClient api,string sessionToken,IProgress<string> progress,CancellationToken token){
   ApplicationData.Current.LocalSettings.Values["Native622AttemptId"]=Guid.NewGuid().ToString("N");
   ApplicationData.Current.LocalSettings.Values["Native622AttemptStartedMs"]=DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
   Directory.CreateDirectory(Xbox622ContentDownload.Root);
   foreach(var name in new[]{"native-activation.log","native-file-bridge.log","native-import-audit.json"}){var path=Path.Combine(Xbox622ContentDownload.Root,name);if(File.Exists(path))File.Copy(path,path+".previous",true);File.WriteAllText(path,"");}
   await api.SendAsync("/api/device/profile",null,sessionToken,token);await AuditCode(progress,token);
   // The launcher AppContainer is not the native title process. Failed host
   // bindings are measured observations, not a reason to fake native success
   // or to assert that a title-specific provider is unavailable to Native622.
   await Xbox622ImportAudit.Run(progress,token);
   await ClientDiagnostics.SubmitAsync(api,sessionToken,"preflight");
   var grant=await api.SendAsync("/api/client-adapter/exchange",new JsonObject{{"build",JsonValue.CreateStringValue(Xbox622ContentDownload.Build)}},sessionToken,token);
   string code=grant.GetNamedString("exchange_code",""),account=grant.GetNamedString("account_id","");double lifetime=grant.GetNamedNumber("expires_in",0);
   if(grant.GetNamedString("build","")!=Xbox622ContentDownload.Build||grant.GetNamedString("origin","")!=api.Origin||grant.GetNamedString("authentication_type","")!="exchangecode"||!Regex.IsMatch(code,@"\A[A-Za-z0-9_-]{43}\z")||!Regex.IsMatch(account,@"\A[a-f0-9]{32}\z")||lifetime<1||lifetime>300||lifetime!=Math.Floor(lifetime))throw new IOException("Native Xbox linked-account launch grant differs. No client was activated.");
   PrepareConfig(new Uri(api.Origin));
   string command=Path.Combine(Xbox622ContentDownload.Root,"GameClean","6.22","UE4CommandLine.txt");Directory.CreateDirectory(Path.GetDirectoryName(command));
   // Only a five-minute, one-use game exchange code crosses to the client.
   // Never put the launcher session, user password or token in a log/URI.
   File.WriteAllText(command,"../../../FortniteGame/FortniteGame.uproject -AUTH_LOGIN=unused -AUTH_TYPE=exchangecode -AUTH_PASSWORD="+code,new UTF8Encoding(false));code=null;grant=null;
   try{
    token.ThrowIfCancellationRequested();
    File.WriteAllText(Path.Combine(Xbox622ContentDownload.Root,"activation.pending"),"Native application activation requested; no completion or entry proof recorded.");
    await ClientDiagnostics.SubmitAsync(api,sessionToken,"before_entry");
    return await Activate(token);
   }catch{if(File.Exists(command))File.Delete(command);var pending=Path.Combine(Xbox622ContentDownload.Root,"activation.pending");if(File.Exists(pending))File.Delete(pending);throw;}
  }
 }
}
