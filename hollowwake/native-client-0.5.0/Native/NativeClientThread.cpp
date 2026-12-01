#include "NativeClientThread.h"
#include <intrin.h>
// A converted image's explicit export is a normal no-argument function. Keep
// the callback parameter equal to that function pointer, as in the inspected
// reference, and preserve the actual result instead of manufacturing zero.
static DWORD WINAPI CallClientExport(void* address){
 // A volatile result prevents the optimizer from turning this into a tail
 // jump: the original entry must return into this worker's call frame.
 volatile int result=reinterpret_cast<NativeClientEntry>(address)();
 return static_cast<DWORD>(result);
}
HRESULT RunNativeClientThread(NativeClientEntry entry,SIZE_T reserve,int* result,NativeClientLogger log,NativeThreadExitCode queryExit,NativeClientHandoff handoff,NativeClientThreadObserver observer){
 if(!entry||!result)return E_POINTER;
 if(handoff!=NativeClientHandoff::OsEntry&&handoff!=NativeClientHandoff::ExportCallback)return E_INVALIDARG;
 // This operation must not become a mandatory API-set import of the launcher.
 // Require the actual OS provider before starting game code; no fabricated exit.
 if(!queryExit){if(log)log("NATIVE_THREAD_BLOCKED missing kernel32.dll!GetExitCodeThread error=127");return HRESULT_FROM_WIN32(ERROR_PROC_NOT_FOUND);}
 SYSTEM_INFO info={};GetNativeSystemInfo(&info);
 if(!reserve||reserve>256*1024*1024||!info.dwAllocationGranularity||reserve%info.dwAllocationGranularity)return E_INVALIDARG;
 // Retain the previously measured direct-OS route for controlled comparison.
 // Neither route changes the PEB or pre-initializes COM on the game thread.
 DWORD id=0;auto peb=reinterpret_cast<void*>(__readgsqword(0x60));
 auto start=handoff==NativeClientHandoff::ExportCallback?&CallClientExport:reinterpret_cast<LPTHREAD_START_ROUTINE>(entry);
 auto parameter=handoff==NativeClientHandoff::ExportCallback?reinterpret_cast<void*>(entry):peb;
 HANDLE thread=CreateThread(nullptr,reserve,start,parameter,STACK_SIZE_PARAM_IS_A_RESERVATION,&id);
 if(!thread)return HRESULT_FROM_WIN32(GetLastError());
 if(observer)observer(id);
 if(log)log(std::string("NATIVE_STARTUP handoff=")+(handoff==NativeClientHandoff::ExportCallback?"export-callback":"os-entry")+" thread="+std::to_string(id)+" stackReserve="+std::to_string(reserve)+"; native TLS; no host COM initialization; engine execution and lobby not confirmed by this log");
 auto wait=WaitForSingleObjectEx(thread,INFINITE,FALSE);DWORD error=wait==WAIT_FAILED?GetLastError():ERROR_SUCCESS,exitCode=0;
 if(wait==WAIT_OBJECT_0&&!queryExit(thread,&exitCode)){error=GetLastError();if(!error)error=ERROR_GEN_FAILURE;}
 CloseHandle(thread);
 if(wait!=WAIT_OBJECT_0||error)return HRESULT_FROM_WIN32(error?error:ERROR_GEN_FAILURE);
 // The OS reports thread completion, which can be a return or ExitThread.
 // Neither outcome establishes engine startup, rendering or successful login.
 *result=static_cast<int>(exitCode);if(log)log("NATIVE_STARTUP nativeThreadExitCode="+std::to_string(exitCode)+"; return versus ExitThread not inferred; lobby not confirmed");return S_OK;
}
