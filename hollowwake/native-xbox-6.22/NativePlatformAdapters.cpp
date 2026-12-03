#include <windows.h>
#include <intrin.h>
#include <cstdint>
#include "../runtime-native-route/NativeSystem.h"

// Original 6.22 kernel ABI: BOOL SetThreadName(HANDLE, PCWSTR), using
// ThreadNameInformation (0x26), a 16-byte UNICODE_STRING and NTSTATUS errors.
// The documented Windows API performs the same real thread-name operation.
extern "C" BOOL WINAPI HW622_SetThreadName(HANDLE thread, PCWSTR name) {
    const DWORD previous=GetLastError();
    if(name){size_t length=0;while(length<32767&&name[length])++length;
        if(length>=32767){SetLastError(ERROR_FILENAME_EXCED_RANGE);return FALSE;}}
    const HRESULT result=SetThreadDescription(thread,name?name:L"");
    if(SUCCEEDED(result)){SetLastError(previous);return TRUE;}
    DWORD error=ERROR_GEN_FAILURE;
    if(HRESULT_FACILITY(result)==FACILITY_WIN32)error=HRESULT_CODE(result);
    else if(static_cast<ULONG>(result)&0x10000000UL){
        using MapStatus=ULONG (WINAPI*)(LONG);
        const auto map=reinterpret_cast<MapStatus>(Hollowwake::ResolveNativeSystemImport("ntdll.dll","RtlNtStatusToDosError"));
        error=map?map(static_cast<LONG>(static_cast<ULONG>(result)&~0x10000000UL)):ERROR_NOT_SUPPORTED;
    }
    SetLastError(error);return FALSE;
}

// Preserve the original 2018 kernel ABI's CPUID model classification. These
// values are its compatibility enum, not a claimed physical Series S/X model.
extern "C" DWORD WINAPI HW622_GetConsoleType() {
    int registers[4]={};__cpuidex(registers,0x4000000d,0);
    const auto model=static_cast<uint32_t>(registers[2])>>16;
    switch(model){case 0x40:return 2;case 0x50:return 3;case 0x58:return 4;default:return 1;}
}
