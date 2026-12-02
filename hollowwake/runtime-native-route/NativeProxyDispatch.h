#pragma once
namespace Hollowwake {
void ConfigurePackagedProxyResolver(void*(*explicitRoute)(const char*,const char*),void(*missing)(const char*,const char*));
// Optional dynamic lookup in an explicitly configured adapter only. The caller
// owns GetProcAddress failure reporting; this does not add a mandatory binding.
void* QueryConfiguredPackagedImport(const char* dll,const char* symbol);
}
extern "C" __declspec(dllexport) void* __cdecl HWResolvePackagedImport(const char*,const char*);
