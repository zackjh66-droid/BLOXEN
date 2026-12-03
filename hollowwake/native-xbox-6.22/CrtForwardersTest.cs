using System;using System.IO;using System.Collections;using System.Collections.Generic;using System.Runtime.InteropServices;using System.Web.Script.Serialization;
class CrtForwardersTest {
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]static extern IntPtr LoadLibraryExW(string path,IntPtr reserved,uint flags);
 [DllImport("kernel32.dll",CharSet=CharSet.Ansi,ExactSpelling=true,SetLastError=true)]static extern IntPtr GetProcAddress(IntPtr h,string name);
 [DllImport("kernel32.dll")]static extern bool FreeLibrary(IntPtr h);
 [UnmanagedFunctionPointer(CallingConvention.Cdecl)]delegate IntPtr Copy(IntPtr to,IntPtr from,UIntPtr bytes);
 static IntPtr Load(string p){var h=LoadLibraryExW(p,IntPtr.Zero,0x1100);if(h==IntPtr.Zero)throw new Exception(Path.GetFileName(p)+" Win32="+Marshal.GetLastWin32Error());return h;}
 static void Main(string[] a){int count=0;var handles=new List<IntPtr>();try{
  var plan=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(File.ReadAllText(a[2]));
  foreach(Dictionary<string,object> p in (IEnumerable)plan["providers"]){
   var target=Load(Path.Combine(a[1],(string)p["target"]));handles.Add(target);var alias=Load(Path.Combine(a[0],(string)p["alias"]));handles.Add(alias);
   foreach(string name in (IEnumerable)p["symbols"]){var expected=GetProcAddress(target,name);if(expected==IntPtr.Zero||GetProcAddress(alias,name)!=expected)throw new Exception("Forwarded export differs from genuine Microsoft code: "+name);count++;}
   if((string)p["alias"]=="HWRT140.dll"){
    var copy=(Copy)Marshal.GetDelegateForFunctionPointer(GetProcAddress(alias,"memcpy"),typeof(Copy));var from=Marshal.AllocHGlobal(16);var to=Marshal.AllocHGlobal(16);
    try{byte[] input={6,2,2,14,0,1,2,3,4,5,6,7,8,9,10,11};Marshal.Copy(input,0,from,16);if(copy(to,from,(UIntPtr)16)!=to)throw new Exception("Genuine memcpy return differs");byte[] output=new byte[16];Marshal.Copy(to,output,0,16);for(int i=0;i<16;i++)if(output[i]!=input[i])throw new Exception("Genuine memcpy bytes differ");}finally{Marshal.FreeHGlobal(from);Marshal.FreeHGlobal(to);}
   }
  }
  if(count!=183)throw new Exception("Original CRT inventory count differs");Console.WriteLine("PASS all 183 forwarders point to actual Microsoft UWP CRT code/data; real memcpy copies and returns the destination. No Fortnite/Xbox execution.");
 }finally{for(int i=handles.Count-1;i>=0;i--)FreeLibrary(handles[i]);}}
}
