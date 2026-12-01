#pragma once
#include "ClientImageStartup.h"
// Opt-in local travel experiment. The ordinary launch route never installs it.
// No network listener, matchmaking, arbitrary command, or fake identity.
HRESULT PrepareSoloPlayground621(HMODULE,SIZE_T,ClientImageQuery,const ClientCompilerImportCopy*,unsigned,const wchar_t* currentGameLog,ClientImageLogger);
void ObserveSoloGameThread621(DWORD);
void StopSoloPlayground621();
