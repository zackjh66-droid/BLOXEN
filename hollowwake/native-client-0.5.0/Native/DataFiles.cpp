// Real file I/O, not a virtual success response. Installed executable images stay
// in the signed package. Only non-code game data maps to this app's LocalState.
#include "DataFiles.h"
#include "../../runtime-native-route/NativeSystem.h"
#include <fileapifromapp.h>
#include <string>
#include <vector>
#include <map>
#include <mutex>
#include <cstring>
#include <cwchar>
#include <algorithm>
#include <atomic>
namespace {
std::atomic<DataFilesFailureLogger> failureLogger{nullptr};
std::atomic<DataFilesLogger> dataLogger{nullptr};std::atomic<unsigned> pakFindLogs{0};
std::recursive_mutex gate;std::wstring package,data,cwd,userGame,userSpeechGraphics;std::wstring clientRoot=L"\\6.21";std::wstring clientPlatform=L"win64";bool bundledContent=false;std::map<std::wstring,std::wstring> code;
void* NativeFileHelper(const char* name){
 if(clientPlatform==L"xboxone")if(auto native=Hollowwake::ResolveNativeSystemImport("kernelx.dll",name))return native;
 return Hollowwake::ResolveNativeSystemImport("kernel32.dll",name);
}
std::wstring Fold(std::wstring value){for(auto& c:value){if(c==L'/')c=L'\\';if(c>=L'A'&&c<=L'Z')c+=32;}if(value.compare(0,4,L"\\\\?\\")==0)value=value.substr(4);return value;}
bool Under(const std::wstring& path,const std::wstring& root){return !root.empty()&&(path==root||path.compare(0,root.size()+1,root+L"\\")==0);}
std::wstring Absolute(const wchar_t* value,bool preserveCase=false){if(!value||wcsnlen_s(value,32768)==32768){SetLastError(ERROR_INVALID_PARAMETER);return {};}
 std::wstring input=preserveCase?std::wstring(value):Fold(value);if(preserveCase){for(auto& c:input)if(c==L'/')c=L'\\';if(input.compare(0,4,L"\\\\?\\")==0)input=input.substr(4);}if(input.empty()){SetLastError(ERROR_INVALID_NAME);return {};}
 if(input.size()>2&&input[1]==L':'&&input[2]!=L'\\'){SetLastError(ERROR_INVALID_NAME);return {};}
 if(!(input.size()>2&&input[1]==L':'&&input[2]==L'\\'))input=cwd+L"\\"+input;
 using Full=DWORD(WINAPI*)(LPCWSTR,DWORD,LPWSTR,LPWSTR*);auto full=reinterpret_cast<Full>(NativeFileHelper("GetFullPathNameW"));if(!full){SetLastError(ERROR_PROC_NOT_FOUND);return {};}
 wchar_t output[32768];auto length=full(input.c_str(),32768,output,nullptr);if(!length||length>=32768){SetLastError(ERROR_FILENAME_EXCED_RANGE);return {};}return preserveCase?std::wstring(output):Fold(output);
}
bool Executable(const std::wstring& name){auto position=name.find_last_of(L'.');auto ext=position==std::wstring::npos?L"":name.substr(position);for(auto bad:{L".exe",L".dll",L".sys",L".com",L".bat",L".cmd",L".ps1",L".vbs",L".msi",L".appx",L".msix"})if(ext==bad)return true;return false;}
std::wstring Map(const wchar_t* name,bool writing){std::lock_guard<std::recursive_mutex> lock(gate);auto logical=Absolute(name);if(logical.empty())return {};
 // Xbox title-content drive aliases are restricted to this selected game's
 // two content trees and exact installed-code/command names. Nothing grants
 // access to another title, arbitrary G: files or a writable executable.
 if(clientPlatform==L"xboxone"){
  if(Under(logical,L"g:\\6.22"))logical=package+clientRoot+logical.substr(7);
  else for(const auto& leaf:{L"fortnitegame",L"engine"}){auto title=std::wstring(L"g:\\")+leaf;if(Under(logical,title)){logical=package+clientRoot+L"\\"+leaf+logical.substr(title.size());break;}}
  if(logical==L"g:\\ue4commandline.txt")logical=package+clientRoot+L"\\ue4commandline.txt";
  for(const auto& image:{L"gamechat2.dll",L"microsoft.xbox.services.dll",L"hwkx622.dll"})if(logical==std::wstring(L"g:\\")+image){logical=package+L"\\"+image;break;}
 }
 // The selected native image contains these literal Xbox title-write roots.
 // Map only those observed subtrees, never an unrestricted T: drive alias.
 if(clientPlatform==L"xboxone")for(const auto& leaf:{L"settings",L"config",L"logs"}){
  auto title=std::wstring(L"t:\\")+leaf;
  if(Under(logical,title)){logical=data+clientRoot+L"\\fortnitegame\\saved\\"+leaf+logical.substr(title.size());break;}
 }
 if(clientPlatform==L"xboxone"&&(logical==package+clientRoot+L"\\ue4commandline.txt"||logical==package+clientRoot+L"\\fortnitegame\\binaries\\xboxone\\ue4commandline.txt")){
  if(writing){SetLastError(ERROR_ACCESS_DENIED);return {};}
  return data+clientRoot+L"\\ue4commandline.txt";
 }
 if(Under(logical,userSpeechGraphics))logical=data+clientRoot+L"\\fortnitegame\\saved\\speech graphics"+logical.substr(userSpeechGraphics.size());
 if(Under(logical,userGame))logical=data+clientRoot+L"\\fortnitegame"+logical.substr(userGame.size());
 if(!writing&&bundledContent&&(Under(logical,data+clientRoot+L"\\fortnitegame\\content")||Under(logical,data+clientRoot+L"\\engine\\binaries\\thirdparty\\cef3\\win64")))logical=package+logical.substr(data.size());
 auto exact=code.find(logical);if(exact!=code.end()){if(writing){SetLastError(ERROR_ACCESS_DENIED);return {};}return exact->second;}
 if(Executable(logical)){SetLastError(ERROR_ACCESS_DENIED);return {};}
 auto root=package+clientRoot;if(!writing&&bundledContent&&(Under(logical,root+L"\\fortnitegame\\content")||Under(logical,root+L"\\engine\\binaries\\thirdparty\\cef3\\win64")))return logical;if(writing&&(Under(logical,root+L"\\fortnitegame\\content")||Under(logical,data+clientRoot+L"\\fortnitegame\\content")||Under(logical,root+L"\\engine\\binaries\\thirdparty\\cef3\\win64")||Under(logical,data+clientRoot+L"\\engine\\binaries\\thirdparty\\cef3\\win64"))){SetLastError(ERROR_ACCESS_DENIED);return {};}if(Under(logical,root)){auto target=data+clientRoot+logical.substr(root.size());if(!writing){WIN32_FILE_ATTRIBUTE_DATA attrs={};if(!GetFileAttributesExFromAppW(target.c_str(),GetFileExInfoStandard,&attrs)&&GetFileAttributesExFromAppW(logical.c_str(),GetFileExInfoStandard,&attrs))return logical;}return target;}
 if(Under(logical,data+clientRoot))return logical;
 SetLastError(ERROR_ACCESS_DENIED);return {};
}
DWORD WINAPI FullPathW(LPCWSTR name,DWORD capacity,LPWSTR output,LPWSTR* filePart){
 if(filePart)*filePart=nullptr;std::lock_guard<std::recursive_mutex> lock(gate);auto full=Absolute(name,true);if(full.empty())return 0;DWORD needed=(DWORD)full.size()+1;if(capacity<needed)return needed;if(!output){SetLastError(ERROR_INVALID_PARAMETER);return 0;}
 std::wmemcpy(output,full.c_str(),needed);auto last=full.find_last_of(L"\\");if(filePart&&last!=std::wstring::npos&&last+1<full.size())*filePart=output+last+1;return needed-1;
}
DWORD WINAPI FullPathA(LPCSTR name,DWORD capacity,LPSTR output,LPSTR* filePart){
 if(filePart)*filePart=nullptr;if(!name||strnlen_s(name,32768)==32768){SetLastError(ERROR_INVALID_PARAMETER);return 0;}
 using FileAnsi=BOOL(WINAPI*)();auto ansi=reinterpret_cast<FileAnsi>(NativeFileHelper("AreFileApisANSI"));if(!ansi){SetLastError(ERROR_PROC_NOT_FOUND);return 0;}UINT page=ansi()?CP_ACP:CP_OEMCP;
 int count=MultiByteToWideChar(page,0,name,-1,nullptr,0);if(!count)return 0;std::vector<wchar_t> wide(count);if(!MultiByteToWideChar(page,0,name,-1,wide.data(),count))return 0;
 std::lock_guard<std::recursive_mutex> lock(gate);auto full=Absolute(wide.data(),true);if(full.empty())return 0;int needed=WideCharToMultiByte(page,0,full.c_str(),-1,nullptr,0,nullptr,nullptr);if(!needed)return 0;if(capacity<(DWORD)needed)return needed;if(!output){SetLastError(ERROR_INVALID_PARAMETER);return 0;}
 if(!WideCharToMultiByte(page,0,full.c_str(),-1,output,capacity,nullptr,nullptr))return 0;auto last=full.find_last_of(L"\\");if(filePart&&last!=std::wstring::npos&&last+1<full.size()){auto prefix=WideCharToMultiByte(page,0,full.data(),(int)last+1,nullptr,0,nullptr,nullptr);if(!prefix)return 0;*filePart=output+prefix;}return needed-1;
}
HANDLE WINAPI Open(LPCWSTR name,DWORD access,DWORD share,LPSECURITY_ATTRIBUTES security,DWORD creation,DWORD attributes,HANDLE templateFile){bool writing=(access&(GENERIC_WRITE|GENERIC_ALL|DELETE|WRITE_DAC|WRITE_OWNER|FILE_WRITE_DATA|FILE_APPEND_DATA))||creation!=OPEN_EXISTING||(attributes&FILE_FLAG_DELETE_ON_CLOSE);auto path=Map(name,writing);if(path.empty())return INVALID_HANDLE_VALUE;
 CREATEFILE2_EXTENDED_PARAMETERS extra={};extra.dwSize=sizeof(extra);extra.dwFileAttributes=attributes&0xffff;extra.dwFileFlags=attributes&0xffe00000;extra.dwSecurityQosFlags=attributes&0x001f0000;extra.lpSecurityAttributes=security;extra.hTemplateFile=templateFile;
 return CreateFile2(path.c_str(),access,share,creation,&extra);
}
HANDLE WINAPI Open2(LPCWSTR name,DWORD access,DWORD share,DWORD creation,LPCREATEFILE2_EXTENDED_PARAMETERS extra){
 if(extra&&extra->dwSize!=sizeof(CREATEFILE2_EXTENDED_PARAMETERS)){SetLastError(ERROR_INVALID_PARAMETER);return INVALID_HANDLE_VALUE;}
 bool writing=(access&(GENERIC_WRITE|GENERIC_ALL|DELETE|WRITE_DAC|WRITE_OWNER|FILE_WRITE_DATA|FILE_APPEND_DATA))||creation!=OPEN_EXISTING||(extra&&(extra->dwFileFlags&FILE_FLAG_DELETE_ON_CLOSE));
 auto path=Map(name,writing);if(path.empty())return INVALID_HANDLE_VALUE;
 return CreateFile2(path.c_str(),access,share,creation,extra);
}
BOOL WINAPI SetAttributes(LPCWSTR name,DWORD attributes){auto path=Map(name,true);return !path.empty()&&SetFileAttributesFromAppW(path.c_str(),attributes);}
BOOL WINAPI MoveData(LPCWSTR source,LPCWSTR destination,DWORD flags){
 // Renames can remove their source, so both paths require write permission.
 // Preserve MoveFileEx's actual flags/errors through the genuine OS operation.
 auto from=Map(source,true);if(from.empty())return FALSE;auto to=Map(destination,true);if(to.empty())return FALSE;
 using Move=BOOL(WINAPI*)(LPCWSTR,LPCWSTR,DWORD);auto move=reinterpret_cast<Move>(NativeFileHelper("MoveFileExW"));
 if(!move){SetLastError(ERROR_PROC_NOT_FOUND);return FALSE;}return move(from.c_str(),to.c_str(),flags);
}
bool FileNameWide(LPCSTR name,std::wstring& wide){
 if(!name||strnlen_s(name,32768)==32768){SetLastError(ERROR_INVALID_PARAMETER);return false;}
 using FileAnsi=BOOL(WINAPI*)();auto ansi=reinterpret_cast<FileAnsi>(NativeFileHelper("AreFileApisANSI"));if(!ansi){SetLastError(ERROR_PROC_NOT_FOUND);return false;}
 UINT page=ansi()?CP_ACP:CP_OEMCP;int needed=MultiByteToWideChar(page,0,name,-1,nullptr,0);if(!needed)return false;std::vector<wchar_t> value(needed);if(!MultiByteToWideChar(page,0,name,-1,value.data(),needed))return false;wide=value.data();return true;
}
HANDLE WINAPI OpenA(LPCSTR name,DWORD access,DWORD share,LPSECURITY_ATTRIBUTES security,DWORD creation,DWORD attributes,HANDLE templateFile){std::wstring wide;if(!FileNameWide(name,wide))return INVALID_HANDLE_VALUE;return Open(wide.c_str(),access,share,security,creation,attributes,templateFile);}
BOOL WINAPI AttributesEx(LPCWSTR name,GET_FILEEX_INFO_LEVELS level,LPVOID output){auto path=Map(name,false);auto result=path.empty()?FALSE:GetFileAttributesExFromAppW(path.c_str(),level,output);auto error=GetLastError();
 // Record actual failures without replacing Boost's error or inventing status.
 // The optional sink is private and bounded by its consumer. Preserve LastError
 // even if allocating/writing the evidence itself fails.
 if(!result&&name&&wcsnlen_s(name,32768)<32768)if(auto logger=failureLogger.load()){try{logger(name,error);}catch(...){}}
 SetLastError(error);return result;
}
DWORD WINAPI Attributes(LPCWSTR name){WIN32_FILE_ATTRIBUTE_DATA result={};return AttributesEx(name,GetFileExInfoStandard,&result)?result.dwFileAttributes:INVALID_FILE_ATTRIBUTES;}
HANDLE FindMapped(LPCWSTR name,FINDEX_INFO_LEVELS level,LPVOID output,FINDEX_SEARCH_OPS operation,LPVOID filter,DWORD flags,const char* api){auto path=Map(name,false);if(path.empty())return INVALID_HANDLE_VALUE;
 auto result=FindFirstFileExFromAppW(path.c_str(),level,output,operation,filter,flags);auto error=GetLastError();
 if((Under(path,data+clientRoot+L"\\fortnitegame\\content\\paks")||Under(path,package+clientRoot+L"\\fortnitegame\\content\\paks"))&&pakFindLogs.fetch_add(1)<16)if(auto logger=dataLogger.load())logger(std::string("NATIVE_DATA_PAK_DISCOVERY api=")+api+" route="+(Under(path,data)?"downloaded-data":"installed-package")+" found="+(result!=INVALID_HANDLE_VALUE?"true":"false")+" error="+std::to_string(result!=INVALID_HANDLE_VALUE?0:error));
 SetLastError(error);return result;
}
HANDLE WINAPI Find(LPCWSTR name,FINDEX_INFO_LEVELS level,LPVOID output,FINDEX_SEARCH_OPS operation,LPVOID filter,DWORD flags){return FindMapped(name,level,output,operation,filter,flags,"FindFirstFileExW");}
HANDLE WINAPI First(LPCWSTR name,LPWIN32_FIND_DATAW output){return FindMapped(name,FindExInfoStandard,output,FindExSearchNameMatch,nullptr,0,"FindFirstFileW");}
BOOL WINAPI Directory(LPCWSTR name,LPSECURITY_ATTRIBUTES security){auto path=Map(name,true);return !path.empty()&&CreateDirectoryFromAppW(path.c_str(),security);}
BOOL WINAPI Delete(LPCWSTR name){auto path=Map(name,true);return !path.empty()&&DeleteFileFromAppW(path.c_str());}
BOOL WINAPI RemoveDataDirectory(LPCWSTR name){auto path=Map(name,true);return !path.empty()&&RemoveDirectoryFromAppW(path.c_str());}
DWORD WINAPI Current(DWORD capacity,LPWSTR output){std::lock_guard<std::recursive_mutex> lock(gate);if(cwd.empty()){SetLastError(ERROR_PATH_NOT_FOUND);return 0;}DWORD needed=(DWORD)cwd.size()+1;if(capacity<needed)return needed;if(!output){SetLastError(ERROR_INVALID_PARAMETER);return 0;}std::wmemcpy(output,cwd.c_str(),needed);return needed-1;}
BOOL WINAPI SetCurrent(LPCWSTR name){std::lock_guard<std::recursive_mutex> lock(gate);auto logical=Absolute(name);if(!Under(logical,package+clientRoot)&&!Under(logical,data+clientRoot)&&!Under(logical,userGame)){SetLastError(ERROR_ACCESS_DENIED);return FALSE;}auto attr=Attributes(logical.c_str());if(attr==INVALID_FILE_ATTRIBUTES||!(attr&FILE_ATTRIBUTE_DIRECTORY)){SetLastError(ERROR_PATH_NOT_FOUND);return FALSE;}cwd=logical;return TRUE;}
}
std::wstring MapReadOnlyImageFile(const wchar_t* name){
 std::lock_guard<std::recursive_mutex> lock(gate);auto logical=Absolute(name);if(logical.empty())return {};
 // A data decoder is not a second executable loader. Do not allow code aliases
 // even though ordinary read-only game file I/O legitimately exposes them.
 if(Executable(logical)){SetLastError(ERROR_ACCESS_DENIED);return {};}
 return Map(name,false);
}
void ConfigureDataFilesLogger(DataFilesLogger logger){dataLogger.store(logger);}
void ConfigureDataFilesFailureLogger(DataFilesFailureLogger logger){failureLogger.store(logger);}
static bool ConfigureProfileDataFiles(const wchar_t* packageRoot,const wchar_t* localRoot,bool xbox622){std::lock_guard<std::recursive_mutex> lock(gate);if(!packageRoot||!localRoot)return false;auto p=Fold(packageRoot),d=Fold(localRoot);while(!p.empty()&&p.back()==L'\\')p.pop_back();while(!d.empty()&&d.back()==L'\\')d.pop_back();if(p.empty()||d.empty()||p==d)return false;auto root=xbox622?L"\\6.22":L"\\6.21";auto platform=xbox622?L"xboxone":L"win64";if(!package.empty())return package==p&&data==d&&clientRoot==root&&clientPlatform==platform;package=p;data=d;clientRoot=root;clientPlatform=platform;WIN32_FILE_ATTRIBUTE_DATA marker={};bundledContent=GetFileAttributesExFromAppW((package+L"\\bundled-content.json").c_str(),GetFileExInfoStandard,&marker)&&!(marker.dwFileAttributes&FILE_ATTRIBUTE_DIRECTORY);cwd=package+clientRoot+L"\\fortnitegame\\binaries\\"+clientPlatform;return true;}
bool ConfigureDataFiles(const wchar_t* packageRoot,const wchar_t* localRoot){return ConfigureProfileDataFiles(packageRoot,localRoot,false);}
bool ConfigureXbox622DataFiles(const wchar_t* packageRoot,const wchar_t* localRoot){return ConfigureProfileDataFiles(packageRoot,localRoot,true);}
bool ConfigureDataFilesUserLocal(const wchar_t* actual){std::lock_guard<std::recursive_mutex> lock(gate);if(!actual||!actual[0]||wcsnlen_s(actual,32768)==32768||data.empty())return false;auto path=Fold(actual);while(!path.empty()&&path.back()==L'\\')path.pop_back();if(path.size()<3||path[1]!=L':'||path[2]!=L'\\'||path.find(L"..")!=std::wstring::npos||Under(path,package)||Under(path,data))return false;auto alias=path+L"\\fortnitegame";if(!userGame.empty())return userGame==alias;userGame=alias;return true;}
bool ConfigureDataFilesSpeechGraphics(const wchar_t* actual){
 std::lock_guard<std::recursive_mutex> lock(gate);
 if(!actual||!actual[0]||wcsnlen_s(actual,32768)==32768||data.empty()){SetLastError(ERROR_INVALID_PARAMETER);return false;}
 auto path=Fold(actual);while(!path.empty()&&path.back()==L'\\')path.pop_back();
 if(path.size()<3||path[1]!=L':'||path[2]!=L'\\'||path.find(L"..")!=std::wstring::npos||Under(path,package)||Under(path,data)){SetLastError(ERROR_INVALID_NAME);return false;}
 auto alias=path+L"\\speech graphics";if(!userSpeechGraphics.empty()){if(userSpeechGraphics==alias)return true;SetLastError(ERROR_ALREADY_INITIALIZED);return false;}
 // This parent was created by normal Saved/config startup handling. Create and
 // validate the real scoped SDK root so Boost's recursive directory creation
 // terminates here instead of inspecting/writing the unrelated user folder.
 auto target=data+clientRoot+L"\\fortnitegame\\saved\\speech graphics";
 if(!CreateDirectoryFromAppW(target.c_str(),nullptr)&&GetLastError()!=ERROR_ALREADY_EXISTS)return false;
 WIN32_FILE_ATTRIBUTE_DATA attributes={};if(!GetFileAttributesExFromAppW(target.c_str(),GetFileExInfoStandard,&attributes))return false;
 if(!(attributes.dwFileAttributes&FILE_ATTRIBUTE_DIRECTORY)||(attributes.dwFileAttributes&FILE_ATTRIBUTE_REPARSE_POINT)){SetLastError(ERROR_ACCESS_DENIED);return false;}
 userSpeechGraphics=alias;return true;
}
bool RegisterCodeFileAlias(const wchar_t* original,const wchar_t* physical){std::lock_guard<std::recursive_mutex> lock(gate);if(!original||!physical||package.empty())return false;auto o=Fold(original),p=Fold(physical);for(auto path:{o,p})if(path.empty()||path[0]==L'\\'||path.find(L':')!=std::wstring::npos||path.find(L"..")!=std::wstring::npos)return false;if(!Executable(o)||!Executable(p))return false;auto key=package+L"\\"+o,value=package+L"\\"+p;auto old=code.find(key);if(old!=code.end())return old->second==value;code[key]=value;code[value]=value;return true;}
void* ResolveDataFileImport(const char* dll,const char* name){if(!dll||!name||(_stricmp(dll,"kernel32.dll")&&_stricmp(dll,"kernelbase.dll")&&_stricmp(dll,"kernelx.dll")&&_strnicmp(dll,"api-ms-win-core-file",20)&&_strnicmp(dll,"api-ms-win-core-processenvironment-",33)))return nullptr;
#define API(n,f) if(!strcmp(name,n))return reinterpret_cast<void*>(&f)
 API("GetFullPathNameW",FullPathW);API("GetFullPathNameA",FullPathA);API("CreateFileW",Open);API("CreateFileA",OpenA);API("CreateFile2",Open2);API("SetFileAttributesW",SetAttributes);API("MoveFileExW",MoveData);API("GetFileAttributesW",Attributes);API("GetFileAttributesExW",AttributesEx);API("FindFirstFileExW",Find);API("FindFirstFileW",First);API("CreateDirectoryW",Directory);API("DeleteFileW",Delete);API("RemoveDirectoryW",RemoveDataDirectory);API("GetCurrentDirectoryW",Current);API("SetCurrentDirectoryW",SetCurrent);
#undef API
 return nullptr;
}
