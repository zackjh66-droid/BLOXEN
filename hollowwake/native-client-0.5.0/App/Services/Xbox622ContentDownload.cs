using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Windows.Data.Json;
using Windows.Storage;

namespace Hollowwake.Services {
 public static class Xbox622ContentDownload {
  public const string Build="6.22-CL-4538154";
  public const long ExpandedBytes=13602202730L;
  public static string Root {get{return Path.Combine(ApplicationData.Current.LocalFolder.Path,"NativeXbox622");}}
  static async Task<JsonObject> InstalledJson(string name){return JsonObject.Parse(await FileIO.ReadTextAsync(await Windows.ApplicationModel.Package.Current.InstalledLocation.GetFileAsync(name)));}
  static long Integer(JsonObject value,string name){double n=value.GetNamedNumber(name);if(n<0||n!=Math.Floor(n)||n>9007199254740991d)throw new IOException("Invalid native Xbox manifest integer.");return checked((long)n);}
  public static async Task<ContentPlan> Plan(){
   var file=await Windows.ApplicationModel.Package.Current.InstalledLocation.GetFileAsync("ContentPlan622.json");string text=await FileIO.ReadTextAsync(file);var doc=JsonObject.Parse(text);var a=doc.GetNamedObject("archive");
   string id;using(var hash=SHA256.Create())id=BitConverter.ToString(hash.ComputeHash(Encoding.UTF8.GetBytes(text))).Replace("-","").ToLowerInvariant();
   var p=new ContentPlan{Build=doc.GetNamedString("build"),Id=id,ArchiveUrl=a.GetNamedString("url"),ArchiveBytes=Integer(a,"bytes"),ArchiveSha256=a.GetNamedString("sha256"),ExpiresAt=DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()+15*60000};
   if(Integer(doc,"schema")!=1||p.Build!=Build)throw new IOException("Native Xbox content profile differs.");
   foreach(var value in doc.GetNamedArray("files")){var f=value.GetObject();p.Files.Add(new ContentFile{Path=f.GetNamedString("path"),Bytes=Integer(f,"bytes"),Sha256=f.GetNamedString("sha256")});}
   if(p.Files.Count!=73||p.Validate()!=ExpandedBytes)throw new IOException("Native Xbox content inventory differs.");
   var index=await InstalledJson("ContentIndex622.json");
   if(Integer(index,"schema")!=1||index.GetNamedString("build")!=p.Build||index.GetNamedString("archiveSha256")!=p.ArchiveSha256||Integer(index,"archiveBytes")!=p.ArchiveBytes)throw new IOException("Native Xbox archive index differs.");
   var entries=new Dictionary<string,JsonObject>(StringComparer.Ordinal);
   foreach(var value in index.GetNamedArray("entries")){var e=value.GetObject();entries.Add(e.GetNamedString("path"),e);}
   if(entries.Count!=p.Files.Count)throw new IOException("Native Xbox archive index count differs.");
   foreach(var f in p.Files){JsonObject e;
    if(!entries.TryGetValue(f.Path,out e)||Integer(e,"bytes")!=f.Bytes||e.GetNamedString("sha256")!=f.Sha256)throw new IOException("Native Xbox archive entry differs.");
    f.Offset=Integer(e,"offset");f.Compressed=Integer(e,"compressed");f.Method=checked((int)Integer(e,"method"));
    if(f.Offset<=0||f.Compressed>p.ArchiveBytes||f.Offset>p.ArchiveBytes-f.Compressed||(f.Method!=0&&f.Method!=8)||(f.Compressed==0&&(f.Bytes!=0||f.Method!=0)))throw new IOException("Native Xbox archive extent differs.");
   }
   return p;
  }
  static async Task<long> FreeBytes(){var info=await ApplicationData.Current.LocalFolder.Properties.RetrievePropertiesAsync(new[]{"System.FreeSpace"});if(!info.ContainsKey("System.FreeSpace"))throw new IOException("Xbox app-storage free space is unavailable.");return checked((long)Convert.ToUInt64(info["System.FreeSpace"]));}
  sealed class Capture:IProgress<ContentProgress>{readonly IProgress<ContentProgress> output;public ContentProgress Last;public Capture(IProgress<ContentProgress> output){this.output=output;}public void Report(ContentProgress state){Last=state;var copy=state.Copy();if(copy.Complete){copy.Complete=false;copy.Phase="Checking Windows storage";}output?.Report(copy);}}
  public static async Task<ContentProgress> Run(ApiClient api,string projectToken,IProgress<string> progress,CancellationToken token,IProgress<ContentProgress> detail=null){
   await api.SendAsync("/api/device/profile",null,projectToken,token);
   var plan=await Plan();Directory.CreateDirectory(Root);string content=Path.Combine(Root,"GameClean"),marker=Path.Combine(Root,"content-ready.txt");
   File.WriteAllText(Path.Combine(Root,"content-location.txt"),"Build: "+Build+"\nPackage: "+Windows.ApplicationModel.Package.Current.Id.FullName+"\nGame data: "+content+"\nSource: "+Xbox622ArchiveSource.Canonical+"\n");
   if(File.Exists(marker))File.Delete(marker);
   try{
    long lastCheck=0;Func<Task> authorize=async()=>{long now=DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();if(now-lastCheck<30000&&now<plan.ExpiresAt)return;await api.SendAsync("/api/device/profile",null,projectToken,token);lastCheck=now;plan.ExpiresAt=now+15*60000;};
    var existing=new HashSet<string>(StringComparer.Ordinal);
    foreach(var f in plan.Files){token.ThrowIfCancellationRequested();try{var file=await StorageFile.GetFileFromPathAsync(Path.GetFullPath(Path.Combine(content,f.Path.Replace('/',Path.DirectorySeparatorChar))));if((await file.GetBasicPropertiesAsync()).Size==(ulong)f.Bytes)existing.Add(f.Path);}catch(FileNotFoundException){}catch(DirectoryNotFoundException){}}
    string resolved=null;long resolvedAt=0;
    Func<Task<string>> source=async()=>{long now=DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();if(resolved!=null&&now-resolvedAt<10*60000)return resolved;await authorize();resolved=await Xbox622ArchiveSource.Resolve(token);resolvedAt=now;return resolved;};
    Func<long,Task> space=async required=>{long free=await FreeBytes();File.WriteAllText(Path.Combine(Root,"content-space-audit.txt"),"availableBytes="+free+"\nrequiredBytes="+required+"\n");if(free<required)throw new IOException("Insufficient Xbox app storage. Need "+(required/1000000000.0).ToString("F2")+" GB free; available "+(free/1000000000.0).ToString("F2")+" GB. Existing 6.21 files have been retained.");};
    var capture=new Capture(detail);
    await Task.Run(()=>ContentTransfer.EnsureIndexed(plan,Root,authorize,space,progress,token,capture,source,existing));
    if(capture.Last==null||!capture.Last.Complete||capture.Last.VerifiedFiles!=73||capture.Last.VerifiedBytes!=ExpandedBytes||capture.Last.OnDiskBytes!=ExpandedBytes)throw new IOException("Native Xbox final data audit is incomplete.");
    if(await ContentDownload.VerifyWindowsFiles(content,plan.Files,token)!=ExpandedBytes)throw new IOException("Windows storage inventory differs from native Xbox game data.");
    await api.SendAsync("/api/device/profile",null,projectToken,token);token.ThrowIfCancellationRequested();
    File.AppendAllText(Path.Combine(Root,"content-location.txt"),"Independent Windows storage pass opened all 73 SHA-256-verified files; bytes="+ExpandedBytes+".\n");detail?.Report(capture.Last);return capture.Last;
   }catch{if(File.Exists(marker))File.Delete(marker);throw;}
  }
 }
}
