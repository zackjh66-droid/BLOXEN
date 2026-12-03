// Hollowwake-owned adapter for native Xbox client file paths only.
// Ordinary Win32 exports forward to their genuine Windows SDK providers.
// Native title memory and graphics are not replaced by dummy implementations.
#include <windows.h>
#include <fileapifromapp.h>
#include <mutex>
#include <string>
#include "../native-client-0.5.0/Native/DataFiles.h"

namespace {
std::once_flag configured;std::wstring logPath;
void Log(const std::string& value){
 if(logPath.empty())return;
 auto handle=CreateFile2(logPath.c_str(),FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,OPEN_ALWAYS,nullptr);
 if(handle==INVALID_HANDLE_VALUE)return;DWORD written=0;auto line=value+"\r\n";WriteFile(handle,line.data(),static_cast<DWORD>(line.size()),&written,nullptr);CloseHandle(handle);
}
bool Configure(){
 try{
  std::call_once(configured,[]{
   auto package=Windows::ApplicationModel::Package::Current->InstalledLocation->Path;
   auto local=Windows::Storage::ApplicationData::Current->LocalFolder->Path;
   std::wstring root=std::wstring(local->Data())+L"\\NativeXbox622";
   logPath=root+L"\\native-file-bridge.log";
   auto data=root+L"\\GameClean";
   if(!ConfigureXbox622DataFiles(package->Data(),data.c_str()))throw ref new Platform::FailureException(L"Native Xbox file namespace initialization rejected");
   for(const auto& image:{L"6.22\\FortniteGame\\Binaries\\XboxOne\\FortniteClient-XboxOne-Shipping.exe",L"HWKX622.dll",L"GameChat2.dll",L"Microsoft.Xbox.Services.dll",L"HWCP140.dll",L"HWVC140.dll",L"HWCC140.dll",L"HWRT140.dll",L"MSVCP110.dll",L"MSVCR110.dll",L"vccorlib110.DLL"})if(!RegisterCodeFileAlias(image,image))throw ref new Platform::FailureException(L"Native Xbox immutable code metadata registration failed");
   ConfigureDataFilesLogger(Log);
   Log("NATIVE622_FILE_BRIDGE configured protected 6.22/XboxOne namespace; no graphics/title-memory substitution; this event does not prove native entry or a lobby");
  });return true;
 }catch(Platform::Exception^ error){Log("NATIVE622_FILE_BRIDGE_FAILED HRESULT="+std::to_string(static_cast<long>(error->HResult)));SetLastError(ERROR_NOT_READY);return false;}
 catch(...){Log("NATIVE622_FILE_BRIDGE_FAILED native exception");SetLastError(ERROR_NOT_READY);return false;}
}
template<class T>T Function(const char* name){if(!Configure())return nullptr;auto fn=ResolveDataFileImport("kernelx.dll",name);if(!fn)SetLastError(ERROR_PROC_NOT_FOUND);return reinterpret_cast<T>(fn);}
}
// Initialization happens on the first real file request in the original caller's
// context. No COM apartment changes, entry invocation or probes in our DllMain.
extern "C" HANDLE WINAPI HW622_CreateFile2(LPCWSTR n,DWORD a,DWORD s,DWORD c,LPCREATEFILE2_EXTENDED_PARAMETERS e){auto f=Function<decltype(&HW622_CreateFile2)>("CreateFile2");return f?f(n,a,s,c,e):INVALID_HANDLE_VALUE;}
extern "C" HANDLE WINAPI HW622_CreateFileW(LPCWSTR n,DWORD a,DWORD s,LPSECURITY_ATTRIBUTES e,DWORD c,DWORD flags,HANDLE h){auto f=Function<decltype(&HW622_CreateFileW)>("CreateFileW");return f?f(n,a,s,e,c,flags,h):INVALID_HANDLE_VALUE;}
extern "C" BOOL WINAPI HW622_GetFileAttributesExW(LPCWSTR n,GET_FILEEX_INFO_LEVELS l,LPVOID o){auto f=Function<decltype(&HW622_GetFileAttributesExW)>("GetFileAttributesExW");return f&&f(n,l,o);}
extern "C" HANDLE WINAPI HW622_FindFirstFileExW(LPCWSTR n,FINDEX_INFO_LEVELS l,LPVOID o,FINDEX_SEARCH_OPS s,LPVOID filter,DWORD flags){auto f=Function<decltype(&HW622_FindFirstFileExW)>("FindFirstFileExW");return f?f(n,l,o,s,filter,flags):INVALID_HANDLE_VALUE;}
extern "C" HANDLE WINAPI HW622_FindFirstFileW(LPCWSTR n,LPWIN32_FIND_DATAW o){auto f=Function<decltype(&HW622_FindFirstFileW)>("FindFirstFileW");return f?f(n,o):INVALID_HANDLE_VALUE;}
extern "C" BOOL WINAPI HW622_DeleteFileW(LPCWSTR n){auto f=Function<decltype(&HW622_DeleteFileW)>("DeleteFileW");return f&&f(n);}
extern "C" BOOL WINAPI HW622_RemoveDirectoryW(LPCWSTR n){auto f=Function<decltype(&HW622_RemoveDirectoryW)>("RemoveDirectoryW");return f&&f(n);}
extern "C" BOOL WINAPI HW622_CreateDirectoryW(LPCWSTR n,LPSECURITY_ATTRIBUTES a){auto f=Function<decltype(&HW622_CreateDirectoryW)>("CreateDirectoryW");return f&&f(n,a);}
extern "C" BOOL WINAPI HW622_SetFileAttributesW(LPCWSTR n,DWORD a){auto f=Function<decltype(&HW622_SetFileAttributesW)>("SetFileAttributesW");return f&&f(n,a);}
extern "C" BOOL WINAPI HW622_MoveFileExW(LPCWSTR from,LPCWSTR to,DWORD flags){auto f=Function<decltype(&HW622_MoveFileExW)>("MoveFileExW");return f&&f(from,to,flags);}
