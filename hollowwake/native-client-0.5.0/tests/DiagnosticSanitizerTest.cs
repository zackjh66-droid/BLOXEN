using System;using System.Linq;using Hollowwake.Services;
class DiagnosticSanitizerTest {
 sealed class MissingMetadataFailure:Exception {public override string StackTrace {get{throw new NotSupportedException();}}}
 sealed class PrivateFailure:Exception {
  public PrivateFailure(string message,Exception inner):base(message,inner){}
  public override string StackTrace {get{return "   at Hollowwake.MainPage.ContentRetry_Click(password=do-not-send-password-or-access-token) in C:\\private\\secret.cs:line 12\n   at https://secret.invalid/?access_token=do-not-send-password-or-access-token\n";}}
 }
 static void Check(bool ok,string reason){if(!ok)throw new Exception(reason);}
 static void Main(){
  Check(DiagnosticSanitizer.EntryInvocationReported("NATIVE_ENTRY thread=123 calling original entry; lobby not confirmed")&&!DiagnosticSanitizer.EntryInvocationReported("NATIVE_ENTRY_RETURN value=621")&&!DiagnosticSanitizer.EntryInvocationReported("No NATIVE_ENTRY calling original entry"),"Entry invocation marker recognition differs from actual production log");
  Check(DiagnosticSanitizer.EntryInvocationReported("NATIVE_ENTRY original client import observed; thread=123 caller=Fortnite621.imports.private.dll RVA=621")&&!DiagnosticSanitizer.EntryInvocationReported("NATIVE_STARTUP handoff=export-callback thread=123")&&!DiagnosticSanitizer.EntryInvocationReported("NATIVE_ENTRY original client import observed; thread=123 caller=other.dll RVA=621"),"A thread-created marker or unrelated caller must not establish actual client execution");
  Check(DiagnosticSanitizer.AttemptPackageVersion(null,"ATTEMPT_BEGIN runtime=0.6.26.0 native-packaged route", "0.6.29.0")=="0.6.26.0","Recovered prior attempt must retain its executed package version");
  Check(DiagnosticSanitizer.AttemptPackageVersion("0.6.29.0","ATTEMPT_BEGIN runtime=0.6.26.0 native-packaged route", "0.6.29.0")=="0.6.29.0","Current attempt version must override older log markers");
  Check(DiagnosticSanitizer.AttemptPackageVersion("https://secret.invalid", "", "0.6.29.0")=="0.6.29.0","Invalid saved metadata must not escape into reports");
  const string secret="do-not-send-password-or-access-token";int omitted;
  var events=DiagnosticSanitizer.Events("NATIVE_PROXY_BLOCKED KERNEL32.dll!__chkstk\nNATIVE_CRASH code=3221225477 address=123456 access=read target=18446744073709551615; exception continues to OS\nNATIVE_LOAD_EXCEPTION HRESULT=-2147467259 password="+secret+"\nNATIVE_STARTUP commandLine=https://example.invalid/?access_token="+secret+"\nCALLed USER personal file\n",out omitted);
  Check(events.Count==4&&omitted==0,"Expected structured native events");
  Check((string)events[0]["name"]=="KERNEL32.dll!__chkstk","Exact import name missing");
  var fault=(System.Collections.Generic.Dictionary<string,object>)events[1]["values"];Check((string)fault["accessType"]=="0"&&(string)fault["target"]=="18446744073709551615","Crash access/target must remain exact strings, without 64-bit precision loss");
  var flattened=String.Join(" ",events.SelectMany(e=>e.Values).Select(v=>v is System.Collections.Generic.Dictionary<string,object>?String.Join(" ",((System.Collections.Generic.Dictionary<string,object>)v).Values):v.ToString()));Check(!flattened.Contains(secret)&&!flattened.Contains("https://"),"Arbitrary log content escaped sanitization");
  Check(DiagnosticSanitizer.Binding("MSVCRT.dll!??2@YAPEAX_K@Z")&&!DiagnosticSanitizer.Binding("https://secret")&&!DiagnosticSanitizer.Binding("DLL!symbol\npassword=x"),"Binding validation failed");
  events=DiagnosticSanitizer.Events("NATIVE_MEMORY bytes=1073741824 total=5368709120 code=1\nNATIVE_WINDOW_UNAVAILABLE USER32.dll!CreateWindowExW Win32=5\nNATIVE_PRESENTATION stage=native-hwnd-create HRESULT=2289696772 width=1920 height=1080 buffers=1 flags=2 windowed=1\nNATIVE_DIAGNOSTIC vectored crash recorder unavailable",out omitted);
  Check(events.Count==4&&(string)((System.Collections.Generic.Dictionary<string,object>)events[0]["values"])["total"]=="5368709120"&&(string)events[1]["name"]=="USER32.dll!CreateWindowExW"&&(string)((System.Collections.Generic.Dictionary<string,object>)events[2]["values"])["code"]=="5","Actual memory budget, window failure and DXGI HRESULT/phase must survive upload sanitization");
  var game=DiagnosticSanitizer.GameEvents("LogWindowsTextInputMethodSystem: Error: Initialization failed while creating the TSF input processor profiles. No such interface supported (0x80004002)\nLogSlate: New Slate User Created.\nLogD3D11RHI: Error: Failed to choose a D3D11 Adapter.\nLogWindows: FPlatformMisc::RequestExit(1)\npassword="+secret);
  Check(game.Count==2&&(string)((System.Collections.Generic.Dictionary<string,object>)game[0]["values"])["code"]=="3"&&DiagnosticSanitizer.GameFailureText(game).Contains("D3D11 graphics adapter"),"The confirmed original engine stop must take priority over a preceding nonfatal IME warning");
  Check(DiagnosticSanitizer.GameEvents("LogWindowsTextInputMethodSystem: Error: Initialization failed").Count==0,"An isolated optional-input warning must not become a fabricated fatal diagnosis");
  events=DiagnosticSanitizer.Events("NATIVE_CRASH_STACK_CANDIDATE stack_index=0 caller=Fortnite621.imports.private.dll RVA=621 raw=secret",out omitted);Check(events.Count==1&&(string)events[0]["caller"]=="Fortnite621.imports.private.dll"&&(string)((System.Collections.Generic.Dictionary<string,object>)events[0]["values"])["stack_index"]=="0", "Bounded crash candidate fields were lost");
  events=DiagnosticSanitizer.Events(String.Join("\n",Enumerable.Repeat("NATIVE_CRASH code=621",300)),out omitted);Check(events.Count==256&&omitted==44,"Diagnostic event bound not accounted for");
  var detail=ManagedFailure.Describe(new PrivateFailure("Layout cycle detected: "+secret,new System.IO.IOException("https://secret.invalid/?token="+secret)),"framework "+secret);
  Check(detail.Contains("category=layout-cycle")&&detail.Contains("Hollowwake.MainPage.ContentRetry_Click")&&detail.Contains("System.IO.IOException")&&!detail.Contains(secret)&&!detail.Contains("https:")&&!detail.Contains("C:")&&!detail.Contains("password="),"Managed failure details exported message, arguments, URL or source path");
  Check(ManagedFailure.Describe(new Exception("unrecognized "+secret),"The application called an interface that was marshalled for a different thread").Contains("category=wrong-thread"),"Framework-only failure category was lost");
  Check(ManagedFailure.Describe(new MissingMetadataFailure())=="category=metadata-unavailable","Unavailable AOT stack metadata broke basic failure recording");
  Console.WriteLine("PASS actual diagnostic field extraction: exact mangled/ordinal imports, native error values, secret/URL/raw-text exclusion, bounded event count. No account secrets or game/Xbox execution.");
 }
}
