#include "../Native/NativeClientThread.h"
#include <objbase.h>
#include <atomic>
#include <fstream>
#include <iostream>
#include <cstdint>
#include <vector>
static std::atomic<DWORD> notifications{0};
static void NTAPI TlsNotify(void*,DWORD reason,void*){if(reason==DLL_THREAD_ATTACH)++notifications;}
#pragma section(".CRT$XLB",long,read)
extern "C" __declspec(allocate(".CRT$XLB")) const PIMAGE_TLS_CALLBACK HollowwakeOwnedTls=TlsNotify;
#pragma comment(linker,"/INCLUDE:_tls_used")
#pragma comment(linker,"/INCLUDE:HollowwakeOwnedTls")
static __declspec(thread) int localValue=17;
static DWORD caller=0,child=0;static HRESULT initial=E_FAIL,sta=E_FAIL,callerSta=E_FAIL;static APTTYPE apartment=APTTYPE_CURRENT;static APTTYPEQUALIFIER qualifier=APTTYPEQUALIFIER_NONE;static SIZE_T reserved=0;static bool tls=false;
static DWORD observed=0;static void Observe(DWORD id){observed=id;}
static int __cdecl Entry(){
 reserved=0;
 child=GetCurrentThreadId();tls=localValue==17;localValue=88;
 initial=CoGetApartmentType(&apartment,&qualifier);
 sta=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
 int marker=0;MEMORY_BASIC_INFORMATION info={};if(!VirtualQuery(&marker,&info,sizeof(info)))return -1;
 auto allocation=info.AllocationBase;auto position=static_cast<BYTE*>(allocation);
 for(unsigned i=0;i<2048;++i){MEMORY_BASIC_INFORMATION region={};if(!VirtualQuery(position,&region,sizeof(region))||region.AllocationBase!=allocation)break;reserved+=region.RegionSize;position+=region.RegionSize;}
 if(SUCCEEDED(sta))CoUninitialize();
 return child!=caller&&tls&&(initial==CO_E_NOTINITIALIZED||(initial==S_OK&&apartment==APTTYPE_MTA&&qualifier==APTTYPEQUALIFIER_IMPLICIT_MTA))&&sta==S_OK&&reserved==1048576&&notifications.load()>0?621:-2;
}
static int __cdecl EarlyExit(){ExitThread(77);return 0;}
static BOOL WINAPI FailedQuery(HANDLE,LPDWORD){SetLastError(ERROR_ACCESS_DENIED);return FALSE;}
static BOOL WINAPI FailedQueryWithoutError(HANDLE,LPDWORD){SetLastError(ERROR_SUCCESS);return FALSE;}
static void Log(const std::string& value){std::cout<<value<<"\n";}
int main(int argc,char** argv){
 if(argc!=2)return 10;caller=GetCurrentThreadId();localValue=99;
 auto initialized=CoInitializeEx(nullptr,COINIT_MULTITHREADED);if(FAILED(initialized))return 11;
 callerSta=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);if(callerSta!=RPC_E_CHANGED_MODE)return 13;
 struct Case{const char* name;bool passed,missing,early,invalid,queryFailure,emptyErrorFailure;HRESULT hr;int result;SIZE_T stack;};std::vector<Case> cases;
 for(auto mode:{NativeClientHandoff::OsEntry,NativeClientHandoff::ExportCallback}){
  child=0;int result=-1;bool missing=RunNativeClientThread(Entry,1048576,&result,Log,nullptr,mode)==HRESULT_FROM_WIN32(ERROR_PROC_NOT_FOUND)&&result==-1&&child==0;
  observed=0;auto hr=RunNativeClientThread(Entry,1048576,&result,Log,&GetExitCodeThread,mode,Observe);auto measuredStack=reserved;
  bool observerMatched=observed!=0&&observed==child&&observed!=caller;
  int earlyResult=123;bool early=SUCCEEDED(RunNativeClientThread(EarlyExit,1048576,&earlyResult,Log,&GetExitCodeThread,mode))&&earlyResult==77;
  bool invalid=RunNativeClientThread(Entry,1,&result,nullptr,&GetExitCodeThread,mode)==E_INVALIDARG;
  int unavailable=-1;bool queryFailure=RunNativeClientThread(Entry,1048576,&unavailable,nullptr,&FailedQuery,mode)==E_ACCESSDENIED&&unavailable==-1;
  bool emptyErrorFailure=RunNativeClientThread(Entry,1048576,&unavailable,nullptr,&FailedQueryWithoutError,mode)==HRESULT_FROM_WIN32(ERROR_GEN_FAILURE)&&unavailable==-1;
  cases.push_back({mode==NativeClientHandoff::OsEntry?"os-entry":"export-callback",SUCCEEDED(hr)&&result==621&&observerMatched&&localValue==99&&invalid&&early&&missing&&queryFailure&&emptyErrorFailure,missing,early,invalid,queryFailure,emptyErrorFailure,hr,result,measuredStack});
 }
 int unused=-1;bool badMode=RunNativeClientThread(Entry,1048576,&unused,nullptr,&GetExitCodeThread,static_cast<NativeClientHandoff>(99))==E_INVALIDARG&&unused==-1;
 CoUninitialize();
 bool passed=badMode;for(const auto& c:cases)passed=passed&&c.passed;
 std::ofstream out(argv[1]);out<<"{\"scope\":\"Production handoff fixtures only; no Fortnite or Xbox execution\",\"passed\":"<<(passed?"true":"false")<<",\"invalidHandoffRejected\":"<<(badMode?"true":"false")<<",\"cases\":[";
 for(size_t i=0;i<cases.size();++i){const auto& c=cases[i];if(i)out<<",";out<<"{\"handoff\":\""<<c.name<<"\",\"passed\":"<<(c.passed?"true":"false")<<",\"hresult\":"<<(unsigned long)c.hr<<",\"entryResult\":"<<c.result<<",\"reservedStackBytes\":"<<c.stack<<",\"missingProviderRejected\":"<<(c.missing?"true":"false")<<",\"explicitThreadExitCodePreserved\":"<<(c.early?"true":"false")<<",\"failedExitQueryRejected\":"<<(c.queryFailure?"true":"false")<<",\"failedQueryWithoutLastErrorRejected\":"<<(c.emptyErrorFailure?"true":"false")<<"}";}
 out<<"]}";
 return passed?0:12;
}
