using System;
using Hollowwake.Services;
class NativeImportProbeTest {
 static void Main(){
  using(var probe=new NativeImportProbe()){
   uint error;
   if(!probe.Resolve("kernel32.dll","GetCurrentProcessId",out error)||error!=0||!probe.ModuleLoaded("kernel32.dll"))throw new Exception("Real loaded OS export did not resolve");
   if(probe.Resolve("kernel32.dll","HollowwakeDefinitelyAbsentExport622",out error)||error!=127||!probe.ModuleLoaded("kernel32.dll"))throw new Exception("Missing export did not preserve actual ERROR_PROC_NOT_FOUND");
   if(probe.Resolve("HWDefinitelyAbsentModule622.dll","AbsentExport",out error)||error!=126||probe.ModuleLoaded("HWDefinitelyAbsentModule622.dll"))throw new Exception("Missing module did not preserve actual ERROR_MOD_NOT_FOUND");
   if(probe.Resolve("HWKX622.dll","GetLastError",out error)||error!=15700)throw new Exception("Owned game/bridge module must remain package-only outside an AppContainer");
  }
  Console.WriteLine("PASS real Windows loader: loaded export, missing export=127, missing module=126. Not Xbox or title-process execution.");
 }
}
