using System;
using System.IO;
using System.Text.RegularExpressions;
using Windows.Data.Json;
using Windows.Storage;

namespace Hollowwake.Services {
 // Closed structured evidence only. Original command lines, credentials and
 // arbitrary native log text never enter the website's diagnostic service.
 public static class Xbox622Diagnostics {
  static string Read(string file){try{if(!File.Exists(file))return "";using(var stream=new FileStream(file,FileMode.Open,FileAccess.Read,FileShare.ReadWrite)){if(stream.Length>1048576)stream.Seek(-1048576,SeekOrigin.End);using(var reader=new StreamReader(stream))return reader.ReadToEnd();}}catch{return "";}}
  static JsonObject Event(string kind,params string[] fields){var values=new JsonObject();for(int i=0;i<fields.Length;i+=2)values[fields[i]]=JsonValue.CreateStringValue(fields[i+1]);return new JsonObject{{"kind",JsonValue.CreateStringValue(kind)},{"values",values}};}
  public static string GameLog(){var logs=Path.Combine(Xbox622ContentDownload.Root,"GameClean","6.22","FortniteGame","Saved","Logs");string latest=null;try{long started=Convert.ToInt64(ApplicationData.Current.LocalSettings.Values["Native622AttemptStartedMs"]??0L);foreach(var file in Directory.GetFiles(logs,"*.log"))if(new DateTimeOffset(File.GetLastWriteTimeUtc(file)).ToUnixTimeMilliseconds()>=started&&(latest==null||File.GetLastWriteTimeUtc(file)>File.GetLastWriteTimeUtc(latest)))latest=file;}catch{}return latest==null?"":Read(latest);}
  public static JsonObject Snapshot(string trigger){
   var settings=ApplicationData.Current.LocalSettings;var id=settings.Values["Native622AttemptId"] as string;if(id==null){id=Guid.NewGuid().ToString("N");settings.Values["Native622AttemptId"]=id;}
   var events=new JsonArray();events.Add(Event("NATIVE_ROUTE","code","622","total","1203"));
   // total=1203 is the original three-image static inventory, not a result.
   // No runtime binding audit has run. No zero-failure compatibility claim.
   var activation=Read(Path.Combine(Xbox622ContentDownload.Root,"native-activation.log"));
   if(activation.Contains("NATIVE622_ACTIVATION_ACCEPTED"))events.Add(Event("NATIVE_STARTUP","code","622"));
   var bridge=Read(Path.Combine(Xbox622ContentDownload.Root,"native-file-bridge.log"));
   if(bridge.Contains("NATIVE622_FILE_BRIDGE configured"))events.Add(Event("NATIVE_DIAGNOSTIC","code","622","flags","1"));
   foreach(Match match in Regex.Matches(bridge,@"NATIVE622_FILE_BRIDGE_FAILED HRESULT=(-[0-9]{1,10})")){int error;if(Int32.TryParse(match.Groups[1].Value,out error)&&error<0){events.Add(Event("NATIVE_STARTUP_FAILED","HRESULT",error.ToString()));break;}}
   Match latest=null;foreach(Match match in Regex.Matches(activation,@"NATIVE622_ACTIVATION_FAILED HRESULT=([0-9A-F]{8})"))latest=match;
   if(latest!=null)events.Add(Event("NATIVE_STARTUP_FAILED","HRESULT","0x"+latest.Groups[1].Value));
   foreach(Match match in Regex.Matches(activation,@"NATIVE622_ACTIVATION_STAGE code=(60|61|70|71|75)\b"))events.Add(Event("NATIVE_DIAGNOSTIC","code","622","flags",match.Groups[1].Value));
   foreach(Match match in Regex.Matches(activation,@"NATIVE622_ACTIVATION_OS_ERROR code=70 HRESULT=([0-9A-F]{8})"))events.Add(Event("NATIVE_STARTUP_FAILED","code","70","HRESULT","0x"+match.Groups[1].Value));
   if(activation.Contains("NATIVE622_ACTIVATION_BOOL_FALSE"))events.Add(Event("NATIVE_DIAGNOSTIC","code","622","flags","71"));
   if(activation.Contains("NATIVE622_ACTIVATION_NO_RESULT"))events.Add(Event("NATIVE_DIAGNOSTIC","code","622","flags","72"));
   foreach(var item in DiagnosticSanitizer.GameEvents(GameLog())){var fields=(System.Collections.Generic.Dictionary<string,object>)item["values"];events.Add(Event("NATIVE_ENGINE_OUTCOME","code",(string)fields["code"]));}
   int omitted;foreach(var item in DiagnosticSanitizer.Events(Read(Path.Combine(Xbox622ContentDownload.Root,"content-data-audit.txt")),out omitted)){var fields=(System.Collections.Generic.Dictionary<string,object>)item["values"];var values=new JsonObject();foreach(var field in fields)values[field.Key]=JsonValue.CreateStringValue((string)field.Value);events.Add(new JsonObject{{"kind",JsonValue.CreateStringValue((string)item["kind"])},{"values",values}});}
   var missing=new JsonArray();int platformTotal=0,platformMissing=0,redirectedMissing=0;
   try{
    var audit=JsonObject.Parse(Read(Xbox622ImportAudit.ReportPath));
    if(audit.GetNamedString("build")==Xbox622ContentDownload.Build&&audit.GetNamedString("context")=="managed-launcher-appcontainer"){
     foreach(var item in audit.GetNamedArray("missing")){var f=item.GetObject();missing.Add(new JsonObject{{"name",JsonValue.CreateStringValue(f.GetNamedString("name"))},{"source",JsonValue.CreateStringValue(f.GetNamedString("source"))},{"error",JsonValue.CreateNumberValue(f.GetNamedNumber("error"))},{"normal",JsonValue.CreateBooleanValue(true)},{"main",JsonValue.CreateBooleanValue(f.GetNamedBoolean("main"))}});}
     // Host measurements are identified by code=623, not title-process proof.
     events.Add(Event("NATIVE_DIAGNOSTIC","code","623","total","1203","registered",audit.GetNamedNumber("measured",0).ToString(),"flags",audit.GetNamedBoolean("complete",false)?"1":"0"));
     if(audit.GetNamedBoolean("complete",false)){platformTotal=(int)audit.GetNamedNumber("platformTotal");platformMissing=(int)audit.GetNamedNumber("platformMissing");redirectedMissing=(int)audit.GetNamedNumber("redirectedMissing");events.Add(Event("NATIVE_ADDITIONAL_PLATFORM_PREFLIGHT","code","623","total",audit.GetNamedNumber("additionalTotal").ToString(),"unresolved",audit.GetNamedNumber("additionalMissing").ToString()));}
     if(!audit.GetNamedBoolean("complete",false)&&audit.ContainsKey("checkingProvider"))events.Add(new JsonObject{{"kind",JsonValue.CreateStringValue("NATIVE_PLATFORM_LOAD_TIME_REQUIRED")},{"name",JsonValue.CreateStringValue(audit.GetNamedString("checkingProvider")+"!"+audit.GetNamedString("checkingSymbol"))},{"caller",JsonValue.CreateStringValue(audit.GetNamedString("checkingImage"))},{"values",new JsonObject{{"code",JsonValue.CreateStringValue("623")}}}});
     if(audit.ContainsKey("auditHRESULT"))events.Add(Event("NATIVE_DIAGNOSTIC","code","623","HRESULT",audit.GetNamedString("auditHRESULT")));
    }
   }catch{}
   return new JsonObject{{"schema",JsonValue.CreateNumberValue(1)},{"build",JsonValue.CreateStringValue(Xbox622ContentDownload.Build)},{"packageVersion",JsonValue.CreateStringValue(ClientDiagnostics.Version())},{"attemptId",JsonValue.CreateStringValue(id)},{"trigger",JsonValue.CreateStringValue(trigger)},{"runtime",JsonValue.CreateStringValue("native-xbox")},{"entryReported",JsonValue.CreateBooleanValue(false)},{"previousAttemptIncomplete",JsonValue.CreateBooleanValue(File.Exists(Path.Combine(Xbox622ContentDownload.Root,"activation.pending")))},{"events",events},{"missing",missing},{"counts",new JsonObject{{"platformTotal",JsonValue.CreateNumberValue(platformTotal)},{"platformMissing",JsonValue.CreateNumberValue(platformMissing)},{"redirectedMissing",JsonValue.CreateNumberValue(redirectedMissing)},{"eventsOmitted",JsonValue.CreateNumberValue(0)}}}};
  }
  public static string Summary(){
   var root=Xbox622ContentDownload.Root;
   var output="Xbox-native 6.22-CL-4538154\nNative title-process imports remain unmeasured.\n";
   string activation=Read(Path.Combine(root,"native-activation.log"));
   Match failure=null;foreach(Match match in Regex.Matches(activation,@"NATIVE622_ACTIVATION_(?:FAILED|OS_ERROR)(?: code=[0-9]+)? HRESULT=([0-9A-F]{8})"))failure=match;
   if(failure!=null)output+="Activation failure: 0x"+failure.Groups[1].Value+". This does not identify a game crash.\n";
   if(activation.Contains("NATIVE622_ACTIVATION_BOOL_FALSE"))output+="The OS launch API returned false without an extended error.\n";
   if(activation.Contains("NATIVE622_ACTIVATION_NOT_REGISTERED"))output+="Native622 was not present in the package application list.\n";
   output+=activation.Contains("NATIVE622_ACTIVATION_ACCEPTED")?"OS accepted the native activation request; entry is unproven.\n":"No accepted native activation is recorded.\n";
   output+=Read(Path.Combine(root,"native-file-bridge.log")).Contains("NATIVE622_FILE_BRIDGE configured")?"The native process used its protected file bridge.\n":"No native file-bridge use is recorded.\n";
   foreach(var item in DiagnosticSanitizer.GameEvents(GameLog())){var fields=(System.Collections.Generic.Dictionary<string,object>)item["values"];string code=(string)fields["code"];if(code=="1")output+="Original engine logged initialization.\n";else if(code=="2")output+="Original Frontend map load was logged.\n";else if(code=="4")output+="Original login flow logged completion; rendered lobby unverified.\n";else if(code=="7")output+="Original game recorded a fatal error.\n";else if(code=="8")output+="Original game requested exit.\n";}
   try{var audit=JsonObject.Parse(Read(Xbox622ImportAudit.ReportPath));if(audit.GetNamedString("context")=="managed-launcher-appcontainer"){
    output+="\nLauncher AppContainer import audit: "+audit.GetNamedNumber("measured",0)+" / 1203 original bindings; "+(audit.GetNamedBoolean("complete",false)?"complete":"interrupted")+". This is not a native title-process audit.\n";
    var entries=audit.GetNamedArray("missing");int shown=0;foreach(var item in entries){var f=item.GetObject();if(shown++>=4)break;output+=f.GetNamedString("name")+" Win32="+f.GetNamedNumber("error")+"\n";}
    if(entries.Count>4)output+="All "+entries.Count+" failures are saved in native-import-audit.json and included in the private upload.\n";
   }}catch{}
   output+="\nLogs: LocalState/NativeXbox622/\nOriginal game log: GameClean/6.22/FortniteGame/Saved/Logs/\nMatchmaking is disabled. No lobby is claimed from these checks.";
   return output;
  }
 }
}
