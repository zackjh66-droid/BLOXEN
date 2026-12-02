using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Threading;
using System.Threading.Tasks;

namespace Hollowwake.Services {
 // Public asset transport only. Project credentials never enter this client.
 // Archive.org redirects to shard hosts; every hop must still name this exact archive.
 public static class Xbox622ArchiveSource {
  public const string FileName="Fortnite_1.0.453.8154_neutral__d5xxtpggmzx6p.zip";
  public const string Canonical="https://archive.org/download/fortnite-xbox-one-dumps/"+FileName;
  public const long ArchiveBytes=13418486878L;
  public static bool Allowed(Uri uri){
   if(uri==null||!uri.IsAbsoluteUri||uri.Scheme!="https"||!uri.IsDefaultPort||uri.UserInfo.Length!=0||uri.Query.Length!=0||uri.Fragment.Length!=0)return false;
   if(uri.Host=="archive.org")return uri.AbsolutePath=="/download/fortnite-xbox-one-dumps/"+FileName;
   if(!uri.Host.EndsWith(".archive.org",StringComparison.OrdinalIgnoreCase))return false;
   // Observed IA shards use /<disk>/items/<identifier>/<file>. No arbitrary path/query.
   var parts=uri.AbsolutePath.Split('/');int disk;
   return parts.Length==5&&Int32.TryParse(parts[1],out disk)&&disk>=0&&disk<=999&&parts[2]=="items"&&parts[3]=="fortnite-xbox-one-dumps"&&parts[4]==FileName;
  }
  public static async Task<string> Resolve(CancellationToken token){
   using(var handler=new HttpClientHandler{AllowAutoRedirect=false,UseCookies=false,Credentials=null})
   using(var http=new HttpClient(handler){Timeout=TimeSpan.FromMinutes(2)})return await Resolve(http,token);
  }
  // The injected client permits deterministic transport tests; production always
  // creates the credential-free, non-redirecting handler above.
  public static async Task<string> Resolve(HttpClient http,CancellationToken token){
   var current=new Uri(Canonical);
   for(int hop=0;hop<6;hop++){
    token.ThrowIfCancellationRequested();if(!Allowed(current))throw new IOException("Native Xbox archive redirect left the pinned source.");
    using(var request=new HttpRequestMessage(HttpMethod.Get,current)){
     request.Headers.Range=new RangeHeaderValue(0,0);
     using(var response=await http.SendAsync(request,HttpCompletionOption.ResponseHeadersRead,token)){
      int status=(int)response.StatusCode;
      if(status==301||status==302||status==303||status==307||status==308){
       if(response.Headers.Location==null)throw new IOException("Archive redirect has no destination.");
       current=new Uri(current,response.Headers.Location);continue;
      }
      var range=response.Content.Headers.ContentRange;
      if(response.StatusCode!=HttpStatusCode.PartialContent||range==null||range.Unit!="bytes"||range.From!=0||range.To!=0||range.Length!=ArchiveBytes||response.Content.Headers.ContentLength!=1)throw new IOException("Native Xbox archive probe did not return the pinned bounded extent.");
      using(var stream=await response.Content.ReadAsStreamAsync()){
       var one=new byte[2];if(await stream.ReadAsync(one,0,1,token)!=1||await stream.ReadAsync(one,1,1,token)!=0)throw new IOException("Archive probe was truncated or oversized.");
      }
      return current.AbsoluteUri;
     }
    }
   }
   throw new IOException("Native Xbox archive exceeded the redirect limit.");
  }
 }
}
