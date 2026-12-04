#pragma once
#include <windows.h>
// An app-owned persistent namespace for the exact Unreal identifiers key.
// All unrelated keys retain the real OS provider and its access checks.
HRESULT InitializeClientRegistry();
void* ResolveClientRegistryImport(const char* module,const char* symbol);
