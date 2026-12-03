using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace Hollowwake.Services {
 // Resolves imports through genuine loaded/package/system OS providers. It never invokes an export,
 // maps an executable, copies a system DLL, or replaces missing API behavior.
 internal sealed class NativeImportProbe:IDisposable {
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,ExactSpelling=true,SetLastError=true)]
  static extern IntPtr LoadPackagedLibrary(string name,uint reserved);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,ExactSpelling=true,SetLastError=true)]
  static extern bool GetModuleHandleExW(uint flags,string name,out IntPtr module);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,ExactSpelling=true,SetLastError=true)]
  static extern IntPtr LoadLibraryExW(string name,IntPtr reserved,uint flags);
  [DllImport("kernel32.dll",CharSet=CharSet.Ansi,ExactSpelling=true,SetLastError=true)]
  static extern IntPtr GetProcAddress(IntPtr module,string name);
  [DllImport("kernel32.dll",ExactSpelling=true,SetLastError=true)]
  static extern bool FreeLibrary(IntPtr module);
  internal sealed class Module {internal IntPtr Handle;internal uint Error;}
  readonly Dictionary<string,Module> modules=new Dictionary<string,Module>(StringComparer.OrdinalIgnoreCase);
  internal bool Resolve(string provider,string symbol,out uint error){
   Module module;
   if(!modules.TryGetValue(provider,out module)){
    IntPtr handle;
    // GetModuleHandleEx increments the reference count, balanced by Dispose.
    // LoadPackagedLibrary alone cannot measure genuine system providers: its
    // search is restricted to the package graph. System fallback is confined
    // to System32, never current directory, LocalState or a downloaded path.
    bool packaged=provider.Equals("HWCP140.dll",StringComparison.OrdinalIgnoreCase)||provider.Equals("HWVC140.dll",StringComparison.OrdinalIgnoreCase)||provider.Equals("HWCC140.dll",StringComparison.OrdinalIgnoreCase)||provider.Equals("HWRT140.dll",StringComparison.OrdinalIgnoreCase)||provider.Equals("HWKX622.dll",StringComparison.OrdinalIgnoreCase)||provider.Equals("GameChat2.dll",StringComparison.OrdinalIgnoreCase)||provider.Equals("Microsoft.Xbox.Services.dll",StringComparison.OrdinalIgnoreCase);
    if(packaged)handle=LoadPackagedLibrary(provider,0);
    else if(!GetModuleHandleExW(0,provider,out handle)){
     handle=LoadPackagedLibrary(provider,0);
     if(handle==IntPtr.Zero)handle=LoadLibraryExW(provider,IntPtr.Zero,0x00000800);
    }
    uint loadError=handle==IntPtr.Zero?unchecked((uint)Marshal.GetLastWin32Error()):0;
    module=new Module{Handle=handle,Error=loadError};modules.Add(provider,module);
   }
   if(module.Handle==IntPtr.Zero){error=module.Error;return false;}
   bool resolved=GetProcAddress(module.Handle,symbol)!=IntPtr.Zero;error=resolved?0:unchecked((uint)Marshal.GetLastWin32Error());return resolved;
  }
  internal bool ModuleLoaded(string provider){Module m;return modules.TryGetValue(provider,out m)&&m.Handle!=IntPtr.Zero;}
  public void Dispose(){foreach(var module in modules.Values)if(module.Handle!=IntPtr.Zero)FreeLibrary(module.Handle);modules.Clear();}
 }
}
