#include <windows.h>
#include <intrin.h>
#include <string>
#include <iostream>
#include <stdexcept>
void Require(bool value,const char* message){if(!value)throw std::runtime_error(message);}
int wmain(int argc,wchar_t**argv){try{
 Require(argc==3,"Expected production proxy and genuine SDK runtime paths");
 SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
 const auto directory=AddDllDirectory(argv[2]);Require(directory!=nullptr,"Genuine SDK runtime directory unavailable");
 const auto module=LoadLibraryExW(argv[1],nullptr,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR|LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);Require(module!=nullptr,"Production proxy could not load");
 using NameThread=BOOL(WINAPI*)(HANDLE,PCWSTR);using ConsoleType=DWORD(WINAPI*)();
 const auto setName=reinterpret_cast<NameThread>(GetProcAddress(module,"SetThreadName"));
 const auto getType=reinterpret_cast<ConsoleType>(GetProcAddress(module,"GetConsoleType"));Require(setName&&getType,"Production adapters absent");
 PWSTR original=nullptr;Require(SUCCEEDED(GetThreadDescription(GetCurrentThread(),&original)),"Read original thread description failed");
 SetLastError(0x1234);Require(setName(GetCurrentThread(),L"Hollowwake worker \x03a9"),"Actual thread naming failed");Require(GetLastError()==0x1234,"Successful naming changed caller error state");
 PWSTR description=nullptr;Require(SUCCEEDED(GetThreadDescription(GetCurrentThread(),&description)),"Read back actual thread name failed");Require(std::wstring(description)==L"Hollowwake worker \x03a9","Thread name did not change in OS");LocalFree(description);
 Require(!setName(nullptr,L"invalid"),"Invalid handle incorrectly succeeded");Require(GetLastError()==ERROR_INVALID_HANDLE,"Invalid handle error was not preserved");
 std::wstring oversized(32767,L'x');Require(!setName(GetCurrentThread(),oversized.c_str()),"Oversized original-ABI name accepted");Require(GetLastError()==ERROR_FILENAME_EXCED_RANGE,"Oversized name error differs");
 Require(setName(GetCurrentThread(),nullptr),"Clear actual thread name failed");description=nullptr;Require(SUCCEEDED(GetThreadDescription(GetCurrentThread(),&description)),"Read cleared name failed");Require(description&&!*description,"Thread name was not cleared");LocalFree(description);
 Require(setName(GetCurrentThread(),original),"Restore actual thread name failed");LocalFree(original);
 int cpu[4]={};__cpuidex(cpu,0x4000000d,0);unsigned model=static_cast<unsigned>(cpu[2])>>16;DWORD expected=1;if(model==0x40)expected=2;else if(model==0x50)expected=3;else if(model==0x58)expected=4;Require(getType()==expected,"Original kernel CPUID compatibility classification differs");
 FreeLibrary(module);RemoveDllDirectory(directory);
 std::cout<<"PASS production DLL: real Unicode thread-name change/read-back/clear/restore, caller error preservation, invalid-handle and oversized-name failures; live CPUID compatibility classification.\n";return 0;
 }catch(const std::exception&error){std::cerr<<error.what()<<" Win32="<<GetLastError()<<"\n";return 1;}}
