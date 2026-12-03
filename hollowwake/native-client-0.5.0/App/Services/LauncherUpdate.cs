using System;
using System.IO;
using System.Net.Http;
using System.Security.Cryptography;
using System.Threading;
using System.Threading.Tasks;
using Windows.ApplicationModel;
using Windows.Data.Json;
using Windows.Storage;

namespace Hollowwake.Services {
    internal static class LauncherUpdate {
        internal static async Task CheckAsync(ApiClient api,string token,IProgress<string> progress,CancellationToken cancel) {
            var data=await api.SendAsync("/api/device/launcher/update",null,token,cancel);
            var current=Package.Current.Id.Version;
            var installed=new Version(current.Major,current.Minor,current.Build,current.Revision);
            Version target;
            if(!Version.TryParse(data.GetNamedString("version"),out target)||target<=installed)return;
            if(data.GetNamedNumber("schema")!=1||data.GetNamedString("identity")!=Package.Current.Id.Name||data.GetNamedString("publisher")!=Package.Current.Id.Publisher||data.GetNamedString("architecture")!="x64")throw new InvalidDataException("Launcher update identity differs");
            var package=data.GetNamedObject("package");
            var path=package.GetNamedString("path");var hash=package.GetNamedString("sha256");
            var size=package.GetNamedNumber("bytes");
            if(path!="/api/device/launcher/package"||size<1||size>536870912||size!=Math.Floor(size)||hash.Length!=64)throw new InvalidDataException("Invalid launcher update manifest");
            foreach(var c in hash)if(!((c>='0'&&c<='9')||(c>='a'&&c<='f')))throw new InvalidDataException("Invalid launcher update hash");
            var folder=await ApplicationData.Current.LocalFolder.CreateFolderAsync("LauncherUpdates",CreationCollisionOption.OpenIfExists);
            var final=Path.Combine(folder.Path,"Hollowwake_"+target+"_x64.msix");
            if(!File.Exists(final)||new FileInfo(final).Length!=(long)size||await HashAsync(final,cancel)!=hash){
                var partial=final+".partial";
                try {
                    using(var handler=new HttpClientHandler{AllowAutoRedirect=false,UseCookies=false})
                    using(var client=new HttpClient(handler){Timeout=TimeSpan.FromMinutes(10)})
                    using(var request=new HttpRequestMessage(HttpMethod.Get,new Uri(new Uri(api.Origin),path))){
                        request.Headers.Authorization=new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer",token);
                        request.Headers.UserAgent.ParseAdd("HollowwakeLauncherUpdate/1.0");
                        // Pin the advertised artifact even if a release is promoted during download.
                        request.Headers.TryAddWithoutValidation("If-Match","\""+hash+"\"");
                        using(var response=await client.SendAsync(request,HttpCompletionOption.ResponseHeadersRead,cancel)){
                            response.EnsureSuccessStatusCode();
                            if(response.Content.Headers.ContentLength!=(long)size)throw new InvalidDataException("Launcher update length differs");
                            using(var input=await response.Content.ReadAsStreamAsync())
                            using(var output=new FileStream(partial,FileMode.Create,FileAccess.Write,FileShare.None,65536,true)){
                                var buffer=new byte[65536];long received=0,last=-1;int count;
                                while((count=await input.ReadAsync(buffer,0,buffer.Length,cancel))>0){
                                    received+=count;if(received>(long)size)throw new InvalidDataException("Oversized launcher update");
                                    await output.WriteAsync(buffer,0,count,cancel);var percent=received*100/(long)size;
                                    if(percent!=last){last=percent;progress.Report("Launcher "+target+": downloading "+percent+"%");}
                                }
                                if(received!=(long)size)throw new InvalidDataException("Incomplete launcher update");
                                await output.FlushAsync(cancel);
                            }
                        }
                    }
                    progress.Report("Verifying launcher "+target+"…");
                    if(await HashAsync(partial,cancel)!=hash)throw new InvalidDataException("Launcher update SHA-256 differs");
                    if(File.Exists(final))File.Delete(final);File.Move(partial,final);
                }finally{if(File.Exists(partial))File.Delete(partial);}
            }
            await FileIO.WriteTextAsync(await folder.CreateFileAsync("ready.json",CreationCollisionOption.ReplaceExisting),new JsonObject{{"version",JsonValue.CreateStringValue(target.ToString())},{"sha256",JsonValue.CreateStringValue(hash)},{"installation",JsonValue.CreateStringValue("xbox_device_portal")}}.Stringify());
            progress.Report("Launcher "+target+" downloaded and verified in LocalState/LauncherUpdates. Installation through Xbox Device Portal is still required; this download has not updated the installed app.");
            if(data.GetNamedString("installation","")=="request_os_update"){
                if(!Windows.Foundation.Metadata.ApiInformation.IsMethodPresent("Windows.Management.Deployment.PackageManager","RequestAddPackageAsync",6))throw new NotSupportedException("OS update request unavailable; verified package retained");
                var marker=Path.Combine(folder.Path,"install-requested-"+target+".txt");
                if(File.Exists(marker)){progress.Report("Launcher update is verified. An OS installation request was already made; see LocalState/LauncherUpdates. It will not be repeated automatically.");return;}
                File.WriteAllText(marker,"OS installation requested; success has not been established.\n");
                progress.Report("Requesting OS installation of launcher "+target+". Xbox may ask for confirmation or close the app to update it.");
                try{
                    var result=await new Windows.Management.Deployment.PackageManager().RequestAddPackageAsync(new Uri(final),null,Windows.Management.Deployment.DeploymentOptions.ForceApplicationShutdown,null,null,null);
                    if(result.ExtendedErrorCode!=null&&result.ExtendedErrorCode.HResult<0)throw result.ExtendedErrorCode;
                    File.AppendAllText(marker,"OS request completed; installed version must be checked after reopening.\n");
                    progress.Report("OS update request completed. Reopen Hollowwake to check its installed version.");
                }catch(Exception error){File.AppendAllText(marker,"OS request failed HRESULT=0x"+error.HResult.ToString("X8")+"\n");throw;}
            }
        }
        private static async Task<string> HashAsync(string path,CancellationToken cancel){
            return await Task.Run(()=>{cancel.ThrowIfCancellationRequested();using(var input=File.OpenRead(path))using(var sha=SHA256.Create()){var buffer=new byte[65536];int count;while((count=input.Read(buffer,0,buffer.Length))>0){cancel.ThrowIfCancellationRequested();sha.TransformBlock(buffer,0,count,null,0);}sha.TransformFinalBlock(new byte[0],0,0);return BitConverter.ToString(sha.Hash).Replace("-","").ToLowerInvariant();}},cancel);
        }
    }
}
