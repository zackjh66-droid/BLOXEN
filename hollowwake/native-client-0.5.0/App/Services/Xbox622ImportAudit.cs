using System;
using System.IO;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Windows.ApplicationModel;
using Windows.Data.Json;
namespace Hollowwake.Services {
 public static class Xbox622ImportAudit {
  public static string ReportPath{get{return Path.Combine(Xbox622ContentDownload.Root,"native-import-audit.json");}}
  static void Save(JsonObject report){string temporary=ReportPath+".tmp";File.WriteAllText(temporary,report.Stringify());if(File.Exists(ReportPath))File.Delete(ReportPath);File.Move(temporary,ReportPath);}
  public static async Task Run(IProgress<string> progress,CancellationToken token){
   string text=File.ReadAllText(Path.Combine(Package.Current.InstalledLocation.Path,"NativeImports622.json"));if(text.Length>1048576)throw new IOException("Native import inventory exceeds fixed limit.");
   var plan=JsonObject.Parse(text);if(plan.GetNamedString("build")!=Xbox622ContentDownload.Build||plan.GetNamedNumber("originalBindings")!=1203)throw new IOException("Native import inventory differs.");
   var imports=plan.GetNamedArray("imports");int originals=0,redirected=0;
   foreach(var item in imports){var f=item.GetObject();string provider=f.GetNamedString("provider"),symbol=f.GetNamedString("symbol"),image=f.GetNamedString("image");if(!Regex.IsMatch(provider,@"\A[A-Za-z0-9_.-]{1,96}\.dll\z",RegexOptions.IgnoreCase)||!Regex.IsMatch(symbol,@"\A[A-Za-z0-9_?@$#.:~+<>\-]{1,220}\z")||!Regex.IsMatch(image,@"\A[A-Za-z0-9_.-]{1,96}\z"))throw new IOException("Native import identity invalid.");if(!f.GetNamedBoolean("additional")){originals++;if(f.GetNamedBoolean("redirected"))redirected++;}}
   if(originals!=1203||redirected!=133)throw new IOException("Native import count differs from the original three-image inventory.");
   await Task.Run(()=>{
    string checking=null;var missing=new JsonArray();int measured=0,primaryMeasured=0,platformMissing=0,redirectedMissing=0,additionalMissing=0;
    var report=new JsonObject{{"schema",JsonValue.CreateNumberValue(1)},{"build",JsonValue.CreateStringValue(Xbox622ContentDownload.Build)},{"context",JsonValue.CreateStringValue("managed-launcher-appcontainer")},{"complete",JsonValue.CreateBooleanValue(false)},{"originalTotal",JsonValue.CreateNumberValue(1203)},{"platformTotal",JsonValue.CreateNumberValue(1070)},{"additionalTotal",JsonValue.CreateNumberValue(imports.Count-1203)},{"missing",missing}};
    Action checkpoint=()=>{report["measured"]=JsonValue.CreateNumberValue(primaryMeasured);report["platformMissing"]=JsonValue.CreateNumberValue(platformMissing);report["redirectedMissing"]=JsonValue.CreateNumberValue(redirectedMissing);report["additionalMissing"]=JsonValue.CreateNumberValue(additionalMissing);Save(report);};checkpoint();
    try{using(var probe=new NativeImportProbe()){
     foreach(var item in imports){token.ThrowIfCancellationRequested();var f=item.GetObject();string provider=f.GetNamedString("provider"),symbol=f.GetNamedString("symbol");bool additional=f.GetNamedBoolean("additional"),redirect=f.GetNamedBoolean("redirected");
      // Persist the exact current module before its real DllMain could execute.
      if(checking!=provider){checking=provider;report["checkingProvider"]=JsonValue.CreateStringValue(provider);report["checkingSymbol"]=JsonValue.CreateStringValue(symbol);report["checkingImage"]=JsonValue.CreateStringValue(f.GetNamedString("image"));checkpoint();}
      uint error;bool resolved=probe.Resolve(provider,symbol,out error),loaded=probe.ModuleLoaded(provider);
      // A NULL result with LastError=0 is still a failure, never dummy success.
      if(!resolved){if(additional)additionalMissing++;else if(redirect)redirectedMissing++;else platformMissing++;missing.Add(new JsonObject{{"name",JsonValue.CreateStringValue(provider+"!"+symbol)},{"image",JsonValue.CreateStringValue(f.GetNamedString("image"))},{"error",JsonValue.CreateNumberValue(error)},{"moduleLoaded",JsonValue.CreateBooleanValue(loaded)},{"main",JsonValue.CreateBooleanValue(f.GetNamedBoolean("main"))},{"additional",JsonValue.CreateBooleanValue(additional)},{"source",JsonValue.CreateStringValue(redirect?"redirected":"platform")}});}
      measured++;if(!additional)primaryMeasured++;if(measured%50==0)progress?.Report("Checking native imports "+primaryMeasured+" / 1203; Xbox title-process availability remains separate.");
     }
    }report["complete"]=JsonValue.CreateBooleanValue(true);report.Remove("checkingProvider");checkpoint();}
    catch(Exception error){report["auditHRESULT"]=JsonValue.CreateStringValue("0x"+error.HResult.ToString("X8"));checkpoint();if(error is OperationCanceledException)throw;}
   },token);
  }
 }
}
