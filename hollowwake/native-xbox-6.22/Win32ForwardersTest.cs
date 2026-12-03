using System;using System.IO;using System.Collections;using System.Collections.Generic;using System.Runtime.InteropServices;using System.Web.Script.Serialization;using System.Diagnostics;
class Win32ForwardersTest {
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]static extern IntPtr LoadLibraryExW(string path,IntPtr reserved,uint flags);
 [DllImport("kernel32.dll",CharSet=CharSet.Ansi,ExactSpelling=true,SetLastError=true)]static extern IntPtr GetProcAddress(IntPtr h,string n);
 [DllImport("kernel32.dll")]static extern bool FreeLibrary(IntPtr h);
 [UnmanagedFunctionPointer(CallingConvention.Winapi)]delegate uint CurrentId();
 [UnmanagedFunctionPointer(CallingConvention.Winapi)]delegate bool Counter(out long value);
 static readonly HashSet<string> owned=new HashSet<string>{"CreateFile2","CreateFileW","GetFileAttributesExW","FindFirstFileExW","FindFirstFileW","DeleteFileW","RemoveDirectoryW","CreateDirectoryW","SetFileAttributesW","MoveFileExW"};
 static IntPtr Load(string path,uint flags){var h=LoadLibraryExW(path,IntPtr.Zero,flags);if(h==IntPtr.Zero)throw new Exception(Path.GetFileName(path)+" Win32="+Marshal.GetLastWin32Error());return h;}
 static void Main(string[] a){var handles=new List<IntPtr>();try{
  foreach(var n in new[]{"vcruntime140_app.dll","concrt140_app.dll","msvcp140_app.dll","vccorlib140_app.dll"})handles.Add(Load(Path.Combine(a[1],n),0x1100));
  var proxy=Load(a[0],0x1100);handles.Add(proxy);var plan=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(File.ReadAllText(a[2]));int checkedCount=0;
  foreach(var p in (Dictionary<string,object>)plan["routes"]){if(owned.Contains(p.Key))continue;var module=Load((string)p.Value,0x800);handles.Add(module);var target=GetProcAddress(module,p.Key);if(target==IntPtr.Zero||GetProcAddress(proxy,p.Key)!=target)throw new Exception("Genuine SDK forwarding differs: "+p.Key);checkedCount++;}
  var current=(CurrentId)Marshal.GetDelegateForFunctionPointer(GetProcAddress(proxy,"GetCurrentProcessId"),typeof(CurrentId));if(current()!=(uint)Process.GetCurrentProcess().Id)throw new Exception("Forwarded real process ID differs");
  var clock=(Counter)Marshal.GetDelegateForFunctionPointer(GetProcAddress(proxy,"QueryPerformanceCounter"),typeof(Counter));long now,later;if(!clock(out now)||!clock(out later)||now<=0||later<now)throw new Exception("Forwarded real clock did not advance");
  if(checkedCount!=134)throw new Exception("Original union Windows forwarding inventory changed");Console.WriteLine("PASS 134 exact Windows SDK forwarders, real process identity and clock. Eight native title operations remain unresolved; no Fortnite/Xbox execution.");
 }finally{for(int i=handles.Count-1;i>=0;i--)FreeLibrary(handles[i]);}}
}
