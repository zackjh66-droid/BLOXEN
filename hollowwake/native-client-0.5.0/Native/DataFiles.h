#pragma once
#include <windows.h>
#include <string>
using DataFilesLogger=void(*)(const std::string&);
void ConfigureDataFilesLogger(DataFilesLogger);
// Private diagnostic sink: exact failed metadata request, original Win32 error.
// It must never be attached to public logs or sent to the general logger.
using DataFilesFailureLogger=void(*)(const wchar_t*,DWORD);
void ConfigureDataFilesFailureLogger(DataFilesFailureLogger);
bool ConfigureDataFiles(const wchar_t* packageRoot,const wchar_t* localDataRoot);
// Separate immutable profile for the selected native Xbox 6.22 candidate.
// Does not implement or substitute Xbox graphics/title-memory operations.
bool ConfigureXbox622DataFiles(const wchar_t* packageRoot,const wchar_t* localDataRoot);
// Exact own-user known-folder alias; all I/O still lands in this app's scoped
// game data, with immutable content and executable restrictions retained.
bool ConfigureDataFilesUserLocal(const wchar_t* actualLocalAppData);
// Speech Graphics uses SHGetKnownFolderPath(LocalAppData), then its own SDK
// directory. Configure only that exact subtree after game Saved exists.
bool ConfigureDataFilesSpeechGraphics(const wchar_t* actualLocalAppData);
bool RegisterCodeFileAlias(const wchar_t* originalRelative,const wchar_t* packageRelative);
void* ResolveDataFileImport(const char* dll,const char* name);

// Resource decoders may read game data, never executable aliases or host files.
std::wstring MapReadOnlyImageFile(const wchar_t* name);
