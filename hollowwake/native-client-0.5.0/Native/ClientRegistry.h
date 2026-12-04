#pragma once
#include <windows.h>
// An app-owned persistent namespace for the exact Unreal identifiers key.
// All unrelated keys retain the real OS provider and its access checks.
HRESULT InitializeClientRegistry();
void* ResolveClientRegistryImport(const char* module,const char* symbol);

// Original desktop registry ABI declarations; UWP headers intentionally omit
// the desktop imports. These types create no eager unsupported dependency.
using ClientRegCreate=LSTATUS(WINAPI*)(HKEY,LPCWSTR,DWORD,LPWSTR,DWORD,REGSAM,LPSECURITY_ATTRIBUTES,PHKEY,LPDWORD);
using ClientRegOpen=LSTATUS(WINAPI*)(HKEY,LPCWSTR,DWORD,REGSAM,PHKEY);
using ClientRegClose=LSTATUS(WINAPI*)(HKEY);
using ClientRegQuery=LSTATUS(WINAPI*)(HKEY,LPCWSTR,LPDWORD,LPDWORD,LPBYTE,LPDWORD);
using ClientRegSet=LSTATUS(WINAPI*)(HKEY,LPCWSTR,DWORD,DWORD,const BYTE*,DWORD);
using ClientRegErase=LSTATUS(WINAPI*)(HKEY,LPCWSTR);
