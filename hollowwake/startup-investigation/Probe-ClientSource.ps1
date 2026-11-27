param([Parameter(Mandatory=$true)][string]$OutputDirectory)
$ErrorActionPreference='Stop'
New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
Add-Type -AssemblyName System.Net.Http
$rows=@()
foreach($uri in @('https://public-build-archives-bucket.erafn.dev/6.21.zip','https://public.simplyblk.xyz/6.21.rar','https://builds.rebootfn.org/6.21.rar')){
 $client=[Net.Http.HttpClient]::new();$client.Timeout=[TimeSpan]::FromSeconds(20)
 $request=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Get,$uri);$request.Headers.Range=[Net.Http.Headers.RangeHeaderValue]::new(0,7)
 $response=$null
 try{
  $response=$client.SendAsync($request,[Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
  $final=$response.RequestMessage.RequestUri
  if($final.Scheme-ne 'https'){throw 'Source redirected away from verified HTTPS'}
  $row=@{source=$uri;status=[int]$response.StatusCode;destination=$final.GetLeftPart([UriPartial]::Path);buildVerified=$false}
  if($response.IsSuccessStatusCode){$stream=$response.Content.ReadAsStreamAsync().GetAwaiter().GetResult();try{$bytes=[byte[]]::new(8);$count=$stream.Read($bytes,0,8);$row.prefixHex=([BitConverter]::ToString($bytes,0,$count)).Replace('-','').ToLowerInvariant()}finally{$stream.Dispose()}}
  $rows+=$row
 }catch{$rows+=@{source=$uri;failureType=$_.Exception.GetType().FullName;hresult=('0x'+$_.Exception.HResult.ToString('X8'));buildVerified=$false}}
 finally{if($response){$response.Dispose()};$request.Dispose();$client.Dispose()}
}
@{scope='Bounded source availability only; redirects recorded without query strings; no archive execution or build identity claim';sources=$rows}|ConvertTo-Json -Depth 5|Set-Content (Join-Path $OutputDirectory 'client-source-availability.json')
