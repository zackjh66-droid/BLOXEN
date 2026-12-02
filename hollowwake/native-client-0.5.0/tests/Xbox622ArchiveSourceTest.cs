using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Threading;
using System.Threading.Tasks;
using Hollowwake.Services;
class Xbox622ArchiveSourceTest {
 static void Check(bool value,string message){if(!value)throw new Exception(message);}
 const string Shard="https://dn710103.ca.archive.org/0/items/fortnite-xbox-one-dumps/"+Xbox622ArchiveSource.FileName;
 sealed class Handler:HttpMessageHandler {
  public int Requests;readonly string mode;
  public Handler(string mode){this.mode=mode;}
  protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request,CancellationToken token){
   Requests++;Check(request.Method==HttpMethod.Get&&request.Headers.Range.ToString()=="bytes=0-0","Probe was not bounded");Check(!request.Headers.Contains("Authorization")&&!request.Headers.Contains("Cookie"),"Probe leaked credentials");
   if(mode=="cancel"){token.ThrowIfCancellationRequested();}
   if(Requests==1||mode=="loop"){
    var response=new HttpResponseMessage(HttpStatusCode.Found);response.Headers.Location=new Uri(mode=="evil"?"https://attacker.invalid/archive":Shard);return Task.FromResult(response);
   }
   Check(request.RequestUri.AbsoluteUri==Shard,"Unexpected archive shard destination");
   var result=new HttpResponseMessage(mode=="ignored"?HttpStatusCode.OK:HttpStatusCode.PartialContent){Content=new ByteArrayContent(mode=="empty"?new byte[0]:new byte[]{80})};
   result.Content.Headers.ContentRange=new ContentRangeHeaderValue(0,0,mode=="changed"?Xbox622ArchiveSource.ArchiveBytes+1:Xbox622ArchiveSource.ArchiveBytes);
   return Task.FromResult(result);
  }
 }
 static async Task Reject(string mode){using(var handler=new Handler(mode))using(var http=new HttpClient(handler)){bool rejected=false;try{await Xbox622ArchiveSource.Resolve(http,CancellationToken.None);}catch(IOException){rejected=true;}Check(rejected,"Unsafe archive response accepted: "+mode);Check(handler.Requests<=6,"Redirect cap exceeded");if(mode=="evil")Check(handler.Requests==1,"Contacted an unapproved redirect destination");}}
 public static void Main(){Run().GetAwaiter().GetResult();}
 static async Task Run(){
  Check(Xbox622ArchiveSource.Allowed(new Uri(Xbox622ArchiveSource.Canonical))&&Xbox622ArchiveSource.Allowed(new Uri(Shard)),"Observed source or shard rejected");
  foreach(var url in new[]{"http://archive.org/download/fortnite-xbox-one-dumps/"+Xbox622ArchiveSource.FileName,Shard+"?token=secret",Shard+"#fragment",Shard.Replace("archive.org","archive.org.evil.invalid"),Shard.Replace("/0/","/other/"),Shard.Replace(".zip",".exe"),Shard.Replace("https://","https://user@"),Shard.Replace(".org/",".org:8443/")})Check(!Xbox622ArchiveSource.Allowed(new Uri(url)),"Unsafe source allowed: "+url);
  using(var handler=new Handler("normal"))using(var http=new HttpClient(handler)){Check(await Xbox622ArchiveSource.Resolve(http,CancellationToken.None)==Shard&&handler.Requests==2,"Exact verified shard was not resolved");}
  foreach(var mode in new[]{"evil","loop","ignored","changed","empty"})await Reject(mode);
  using(var cancel=new CancellationTokenSource())using(var handler=new Handler("cancel"))using(var http=new HttpClient(handler)){cancel.Cancel();bool rejected=false;try{await Xbox622ArchiveSource.Resolve(http,cancel.Token);}catch(OperationCanceledException){rejected=true;}Check(rejected&&handler.Requests==0,"Cancelled probe issued a request");}
  Console.WriteLine("PASS bounded native-archive redirect resolution, exact host/path/size pins, hostile redirect rejection, cancellation, no asset-host credentials. No game/Xbox execution.");
 }
}
