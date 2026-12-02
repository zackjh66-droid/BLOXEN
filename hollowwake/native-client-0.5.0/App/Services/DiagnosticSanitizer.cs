// Source-owned structured diagnostics: no arbitrary log text, URLs, credentials,
// command lines, file contents or environment values enter a report.
using System;using System.Collections.Generic;using System.Text.RegularExpressions;
namespace Hollowwake.Services {
 public static class DiagnosticSanitizer {
  public static readonly HashSet<string> Kinds=new HashSet<string>(("ATTEMPT_BEGIN NATIVE_PREFLIGHT NATIVE_DYNAMIC_PREFLIGHT NATIVE_ADDITIONAL_PLATFORM_PREFLIGHT NATIVE_CLIENT_EXCEPTION NATIVE_DATA_SAVED_BRIDGE NATIVE_DATA_PAK_DISCOVERY NATIVE_PLATFORM_PREFLIGHT NATIVE_PROVIDER_PREFLIGHT NATIVE_CAPABILITY_UNAVAILABLE NATIVE_PLATFORM_LOAD_TIME_REQUIRED NATIVE_PROXY_BLOCKED NATIVE_LOAD_BLOCKED NATIVE_LOAD_FAILED NATIVE_LOAD_EXCEPTION NATIVE_STARTUP_FAILED NATIVE_STARTUP_BOUND NATIVE_THREAD_FAILED NATIVE_ENTRY NATIVE_CRASH NATIVE_CRASH_STACK_CANDIDATE NATIVE_DYNAMIC_IMPORT_MISSING NATIVE_LOAD NATIVE_STARTUP NATIVE_ROUTE NATIVE_ENGINE_OUTCOME NATIVE_MEMORY NATIVE_PRESENTATION NATIVE_WINDOW_UNAVAILABLE NATIVE_DIAGNOSTIC NATIVE_PACKAGE_METADATA DEPENDENCY IMPORT UNWIND PROTECT HASH MAP RELOC STOP CALLED_UNSUPPORTED CRASH EXECUTE CLIENT_NOT_READY USER_REQUESTED CONTENT_READY CONTENT_FAILED CONTENT_INVENTORY CONTENT_TRANSFER CONTENT_DATA_READY CONTENT_DATA_PENDING CONTENT_CODE CONTENT_SPACE_BEFORE CONTENT_SPACE_AFTER OTHER_NATIVE_FAILURE").Split(' '));
  static readonly Regex binding=new Regex(@"^[A-Za-z0-9_.-]{1,96}![A-Za-z0-9_?@$#.:~+<>\-]{1,220}$");
  static readonly Regex searchBinding=new Regex(@"[A-Za-z0-9_.-]{1,96}![A-Za-z0-9_?@$#.:~+<>\-]{1,220}");
  static readonly Regex numbers=new Regex(@"\b(code|error|HRESULT|Win32|RVA|address|target|bytes|unresolved|total|registered|missing|windowBind|controllerCount|stack_index|thread|nativeThreadExitCode|stackReserve|width|height|format|buffers|samples|quality|flags|windowed)=(-?(?:0x)?[0-9a-fA-F]{1,20})(?=\s|;|,|$)");
  // Retain the legacy call-attempt marker; the import observation additionally
  // requires actual main-image code on the original entry thread. Neither
  // marker establishes engine initialization, rendering or a lobby.
  public static bool EntryInvocationReported(string text){return Regex.IsMatch(text??"",@"(?m)^NATIVE_ENTRY (?:thread=[0-9]+ )?calling original entry(?:;|$)")||Regex.IsMatch(text??"",@"(?m)^NATIVE_ENTRY original client import observed; thread=[0-9]+ caller=Fortnite621\.imports\.private\.dll RVA=[0-9]+(?:\r?$)");}
  // A next-start upload can recover an attempt from the PREVIOUS installed
  // version. Its current launcher version does not identify the executed code.
  public static string AttemptPackageVersion(string saved,string native,string current){
   const string version=@"[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}";
   if(saved!=null&&Regex.IsMatch(saved,@"\A"+version+@"\z"))return saved;
   var matches=Regex.Matches(native??"",@"(?m)^ATTEMPT_BEGIN runtime=("+version+@")(?= |\r?$)");
   return matches.Count>0?matches[matches.Count-1].Groups[1].Value:current;
  }
  public static bool Binding(string text){return text!=null&&binding.IsMatch(text);}
  // Original game-log outcomes, not arbitrary log uploads. Only fixed numeric
  // classifications leave the app; account IDs, URLs, tokens and paths do not.
  public static List<Dictionary<string,object>> GameEvents(string text){
   var result=new List<Dictionary<string,object>>();var seen=new HashSet<int>();
   foreach(var line in (text??"").Split(new[]{'\n'},StringSplitOptions.RemoveEmptyEntries)){
    int code=0;
    if(line.Contains("LogD3D11RHI: Error: Failed to choose a D3D11 Adapter."))code=3;
    else if(line.Contains("LogInit: Display: Game Engine Initialized."))code=1;
    else if(Regex.IsMatch(line,@"LogLoad: Took [0-9.]+ seconds to LoadMap\(/Game/Maps/Frontend\)"))code=2;
    else if(line.Contains("[UFortUIStateWidget_Login::EndMOTDFlow] Logged in"))code=4;
    else if(Regex.IsMatch(line,@"LogLoad: Took [0-9.]+ seconds to LoadMap\(/Game/Athena/Maps/Athena_Terrain"))code=5;
    else if(line.Contains("Couldn't spawn player: client_missing_unique_id"))code=6;
    else if(line.Contains("Fatal error:"))code=7;
    else if(Regex.IsMatch(line,@"FPlatformMisc::RequestExit\([01]\)"))code=8;
    if(code!=0&&seen.Add(code))result.Add(new Dictionary<string,object>{{"kind","NATIVE_ENGINE_OUTCOME"},{"values",new Dictionary<string,object>{{"code",code.ToString()}}}});
   }return result;
  }
  public static string GameFailureText(IEnumerable<Dictionary<string,object>> events){
   foreach(var value in events){var fields=value["values"] as Dictionary<string,object>;var code=fields==null?"":fields["code"] as string;
    if(code=="3")return "Original Fortnite stopped while choosing a D3D11 graphics adapter.";
    if(code=="6")return "Original Fortnite could not spawn the local player: client_missing_unique_id.";
    if(code=="7")return "Original Fortnite recorded a fatal error. Its game log contains the details.";
   }return null;
  }
  public static List<Dictionary<string,object>> Events(string text,out int omitted){
   var result=new List<Dictionary<string,object>>();
   foreach(var line in (text??"").Split(new[]{'\n'},StringSplitOptions.RemoveEmptyEntries)){
    string kind=null;foreach(Match word in Regex.Matches(line,@"\b[A-Z][A-Z0-9_]{1,60}\b"))if(Kinds.Contains(word.Value)){kind=word.Value;break;}if(kind==null)continue;
    if(kind=="NATIVE_PACKAGE_METADATA"){
     // This kind has its own complete grammar. A malformed digest, extra text,
     // URL, arbitrary filename or embedded credential cannot become metadata.
     var metadata=Regex.Match(line,@"\ANATIVE_PACKAGE_METADATA code=([123]) (?:(?:bytes=([1-9][0-9]{0,6}) sha256=([a-f0-9]{64}))|(?:Win32=([1-9][0-9]{0,9}))|(?:HRESULT=(-[0-9]{1,10})))\r?\z");
     if(!metadata.Success)continue;
     var fields=new Dictionary<string,object>{{"code",metadata.Groups[1].Value}};
     if(metadata.Groups[3].Success){int size;if(!Int32.TryParse(metadata.Groups[2].Value,out size)||size>4194304)continue;fields["bytes"]=size.ToString();fields["sha256"]=metadata.Groups[3].Value;}
     else if(metadata.Groups[4].Success){uint error;if(!UInt32.TryParse(metadata.Groups[4].Value,out error))continue;fields["Win32"]=error.ToString();}
     else{int status;if(!Int32.TryParse(metadata.Groups[5].Value,out status)||status>=0)continue;fields["HRESULT"]=status.ToString();}
     result.Add(new Dictionary<string,object>{{"kind",kind},{"values",fields}});continue;
    }
    var values=new Dictionary<string,object>();foreach(Match m in numbers.Matches(line))values[m.Groups[1].Value]=m.Groups[2].Value;
    if(kind=="NATIVE_PRESENTATION"){var stages=new[]{"request","native-create","composition-attach","native-hwnd-request","native-hwnd-create","unsupported-request","unsupported-format"};for(int i=0;i<stages.Length;i++)if(line.Contains("stage="+stages[i]+" ")){values["code"]=(i+1).ToString();break;}}
    if(kind=="NATIVE_CRASH"){
     var access=Regex.Match(line,@"\baccess=(read|write|execute)(?=\s|;|,|$)");if(access.Success)values["accessType"]=access.Groups[1].Value=="read"?"0":access.Groups[1].Value=="write"?"1":"8";
    }else values.Remove("target");
    var entry=new Dictionary<string,object>{{"kind",kind},{"values",values}};
    var name=searchBinding.Match(line);if(name.Success&&Binding(name.Value))entry["name"]=name.Value;
    var caller=Regex.Match(line,@"\bcaller=([A-Za-z0-9_.-]{1,96})(?=\s|;|,|$)");if(caller.Success)entry["caller"]=caller.Groups[1].Value;
    result.Add(entry);
   }
   omitted=Math.Max(0,result.Count-256);if(omitted>0)result.RemoveRange(0,omitted);return result;
  }
 }
}
