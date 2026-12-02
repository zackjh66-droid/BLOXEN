#include <windows.h>
#include "../Native/DataFiles.h"
#include <filesystem>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <cstring>
static void Check(bool v,const char* reason){if(!v)throw std::runtime_error(reason);}
template<class T>T Api(const char* name){auto pointer=ResolveDataFileImport("kernelx.dll",name);if(!pointer)throw std::runtime_error(name);return reinterpret_cast<T>(pointer);}
#define API(n) Api<decltype(&n)>(#n)
static unsigned failureCount=0;static std::wstring failurePath;static DWORD failureError=0;
static void Failure(const wchar_t* path,DWORD error){++failureCount;failurePath=path;failureError=error;SetLastError(ERROR_BUSY);}
int wmain(int count,wchar_t** args){try{
 Check(count==2||count==3,"Owned scratch directory required");bool bundled=count==3&&!wcscmp(args[2],L"bundled");auto root=std::filesystem::absolute(args[1]);auto package=root/L"Package";auto data=root/L"LocalState/GameClean";auto relative=std::filesystem::path(L"6.22/FortniteGame/Content/Paks");std::filesystem::create_directories(data/relative);std::filesystem::create_directories(package/L"6.22/FortniteGame/Binaries/XboxOne");std::ofstream(data/relative/L"owned.pak",std::ios::binary)<<"owned-data-fixture";std::ofstream(package/L"OwnedCode.dll",std::ios::binary)<<"owned-code-header-fixture";
 if(bundled){std::filesystem::create_directories(package/relative);std::ofstream(package/L"bundled-content.json")<<"owned signed-marker fixture";std::ofstream(package/relative/L"owned.pak")<<"owned-data-fixture";std::ofstream(data/relative/L"owned.pak")<<"stale-local-data";}
 Check(ConfigureXbox622DataFiles(package.c_str(),data.c_str()),"Data namespace configuration failed");Check(!ConfigureDataFiles(package.c_str(),data.c_str()),"Native namespace could silently change to the Windows profile");Check(!ResolveDataFileImport("kernelx.dll","TitleMemoryStatus"),"File bridge must not invent a title-memory implementation");Check(RegisterCodeFileAlias(L"6.22/Engine/OwnedCode.dll",L"OwnedCode.dll"),"Installed code alias registration failed");
 auto logical=package/relative/L"owned.pak";logical.make_preferred();auto handle=API(CreateFileW)(logical.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Installed-path data request did not map to LocalState");char bytes[64]={};DWORD read=0;Check(ReadFile(handle,bytes,64,&read,nullptr)&&std::string(bytes,read)=="owned-data-fixture","Actual file read returned wrong bytes");CloseHandle(handle);
 // Reproduce the host-CWD mismatch, then validate the production resolver via I/O.
 const wchar_t* relativeInput=L"..\\..\\Content\\Paks\\owned.pak";wchar_t expanded[32768]={};wchar_t* leaf=nullptr;
 Check(::GetFullPathNameW(relativeInput,32768,expanded,&leaf)>0,"Actual host path expansion failed");Check(API(CreateFileW)(expanded,GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE,"Fixture no longer reproduces unrelated host CWD; re-evaluate namespace test");
 DWORD needed=API(GetFullPathNameW)(relativeInput,0,nullptr,nullptr);Check(needed>1&&needed<32768,"Virtual full-path size query failed");Check(API(GetFullPathNameW)(relativeInput,32768,expanded,&leaf)==needed-1&&leaf&&!wcscmp(leaf,L"owned.pak")&&!_wcsicmp(expanded,logical.c_str()),"Logical full path/basename differs");
 handle=API(CreateFileW)(expanded,GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Expanded game-relative path did not reach actual data");read=0;Check(ReadFile(handle,bytes,sizeof(bytes),&read,nullptr)&&std::string(bytes,read)=="owned-data-fixture","Expanded-path data bytes differ");CloseHandle(handle);
 wchar_t tiny[2]={};leaf=(wchar_t*)621;Check(API(GetFullPathNameW)(relativeInput,2,tiny,&leaf)==needed&&!leaf,"Full-path insufficient buffer contract failed");
 char expandedA[32768]={};char* leafA=nullptr;auto bytesA=API(GetFullPathNameA)("../../Content/Paks/owned.pak",32768,expandedA,&leafA);Check(bytesA&&leafA&&!strcmp(leafA,"owned.pak"),"ANSI full-path basename failed");std::wstring wideA;for(auto c:std::string(expandedA))wideA+=(wchar_t)(unsigned char)c;Check(!_wcsicmp(wideA.c_str(),logical.c_str()),"ANSI full path used host cwd");
 // Exact relative form reported by the real client's descriptor dialog. This
 // is an owned routing fixture, never a replacement Fortnite project file.
 auto descriptor=data/L"6.22/FortniteGame/OwnedRoute.uproject";std::ofstream(descriptor)<<"owned-descriptor-route-fixture";
 handle=API(CreateFileW)(L"../../../FortniteGame/OwnedRoute.uproject",GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Original descriptor-style relative path did not reach LocalState");read=0;Check(ReadFile(handle,bytes,sizeof(bytes),&read,nullptr)&&std::string(bytes,read)=="owned-descriptor-route-fixture","Descriptor-style route did not read actual owned file bytes");CloseHandle(handle);
 Check(API(CreateFileW)(L"../../../FortniteGame/MissingOwnedRoute.uproject",GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_FILE_NOT_FOUND,"Missing descriptor-style input manufactured success");
 std::cout<<"PASS reproduced raw host-CWD mismatch; ANSI/Unicode full-path expansion, basename pointer, size/buffer semantics and actual expanded-path data read use the game's configured namespace.\n";
 WIN32_FIND_DATAW found={};auto pattern=package/relative/L"*.pak";auto search=API(FindFirstFileExW)(pattern.c_str(),FindExInfoBasic,&found,FindExSearchNameMatch,nullptr,0);Check(search!=INVALID_HANDLE_VALUE&&!wcscmp(found.cFileName,L"owned.pak"),"Actual data enumeration failed");FindClose(search);
 // The actual main 6.22 image imports FindFirstFileW, not ExW. A raw
 // search of the signed package has no downloaded PAKs in the streaming route.
 if(!bundled){WIN32_FIND_DATAW raw={};auto bad=::FindFirstFileW(pattern.c_str(),&raw);Check(bad==INVALID_HANDLE_VALUE,"Owned fixture no longer reproduces missing package-side PAK discovery");}
 found={};search=API(FindFirstFileW)(L"../../../FortniteGame/Content/Paks/*.pak",&found);Check(search!=INVALID_HANDLE_VALUE&&!wcscmp(found.cFileName,L"owned.pak"),"Actual main-image FindFirstFileW did not discover mapped PAK");
 WIN32_FIND_DATAW next={};Check(!FindNextFileW(search,&next)&&GetLastError()==ERROR_NO_MORE_FILES,"Mapped FindFirstFileW did not return a real enumerable OS handle");FindClose(search);
 handle=API(CreateFileA)("../../../FortniteGame/Content/Paks/owned.pak",GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Main-image ANSI data open did not map to the same data namespace");read=0;Check(ReadFile(handle,bytes,sizeof(bytes),&read,nullptr)&&std::string(bytes,read)=="owned-data-fixture","Main-image ANSI open returned different actual data bytes");CloseHandle(handle);
 Check(API(CreateFileA)("../../../FortniteGame/Content/Paks/owned.pak",GENERIC_WRITE,0,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"ANSI open made verified content writable");
 Check(API(CreateFileA)("../../../../outside.txt",GENERIC_READ,0,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"ANSI open escaped the data namespace");
 Check(API(CreateFileA)(nullptr,GENERIC_READ,0,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_INVALID_PARAMETER,"Invalid ANSI path manufactured a valid handle");
 std::cout<<"PASS exact main-client FindFirstFileW/CreateFileA imports use actual mapped PAK discovery/read handles; raw package search fails, real enumeration ends normally, write/traversal/null-path rejection retained.\n";
 auto code=package/L"6.22/Engine/OwnedCode.dll";handle=API(CreateFileW)(code.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Installed native code metadata alias failed");CloseHandle(handle);Check(API(CreateFileW)(code.c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Installed executable write was admitted");
 auto unregistered=data/relative/L"unknown.dll";Check(API(CreateFileW)(unregistered.c_str(),GENERIC_READ,0,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"LocalState executable read/load source admitted");
 auto outside=package/L"6.22/../../outside.txt";Check(API(CreateFileW)(outside.c_str(),GENERIC_READ,0,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Traversal escaped game data namespace");
 Check(API(CreateFileW)(logical.c_str(),GENERIC_WRITE,0,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Verified content was writable by guest code");auto savedRelative=std::filesystem::path(L"6.22/FortniteGame/Saved");std::filesystem::create_directories(data/savedRelative);auto created=package/savedRelative/L"settings.ini";handle=API(CreateFileW)(created.c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Own data write failed");DWORD wrote=0;Check(WriteFile(handle,"saved",5,&wrote,nullptr)&&wrote==5,"Own data write bytes failed");CloseHandle(handle);std::ifstream saved(data/savedRelative/L"settings.ini");std::string text;saved>>text;Check(text=="saved","Mapped write did not persist physically");
 auto userLocal=root/L"UserLocal";Check(ConfigureDataFilesUserLocal(userLocal.c_str()),"Own known-folder alias configuration failed");auto userSaved=userLocal/L"FortniteGame/Saved";auto userLog=userSaved/L"owned.log";
 auto userAttrs=API(GetFileAttributesW)((userLocal/L"FortniteGame").c_str());Check(userAttrs!=INVALID_FILE_ATTRIBUTES&&(userAttrs&FILE_ATTRIBUTE_DIRECTORY),"Aliased game root did not exist in the actual data namespace");
 handle=API(CreateFileW)(userLog.c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Known-folder Saved write did not map to scoped data");DWORD userWrote=0;Check(WriteFile(handle,"actual-owned-log",16,&userWrote,nullptr)&&userWrote==16,"Known-folder log write failed");CloseHandle(handle);std::ifstream userRead(data/savedRelative/L"owned.log");std::string userText;userRead>>userText;Check(userText=="actual-owned-log"&&!std::filesystem::exists(userLog),"Known-folder write reached a host-user path or wrong bytes");
 Check(API(CreateFileW)((userLocal/L"FortniteGame/Content/Paks/owned.pak").c_str(),GENERIC_WRITE,0,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Known-folder alias allowed content mutation");
 Check(API(CreateFileW)((userLocal/L"FortniteGame/Saved/outside.dll").c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Known-folder alias allowed executable writes");
 Check(API(CreateFileW)((userLocal/L"FortniteGame/../unrelated.txt").c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Known-folder alias escaped its exact game subtree");
 // Native title-content G: aliases remain scoped to the selected game's data.
 for(const auto& name:{L"G:\\FortniteGame\\Content\\Paks\\owned.pak",L"G:\\6.22\\FortniteGame\\Content\\Paks\\owned.pak"}){
  handle=API(CreateFile2)(name,GENERIC_READ,FILE_SHARE_READ,OPEN_EXISTING,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Native title-content alias did not reach real game data");read=0;Check(ReadFile(handle,bytes,sizeof(bytes),&read,nullptr)&&std::string(bytes,read)=="owned-data-fixture","Native title-content alias changed actual bytes");CloseHandle(handle);
  Check(API(CreateFile2)(name,GENERIC_WRITE,0,OPEN_EXISTING,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Native title-content alias made verified data writable");
 }
 Check(API(CreateFileW)(L"G:\\unrelated.txt",GENERIC_READ,0,nullptr,OPEN_EXISTING,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Native title-content alias exposed unrelated title files");
 // A launcher-owned command file supplies the bounded game exchange ticket;
 // original game code cannot replace it or read unrelated launcher secrets.
 {std::ofstream ownedCommand(data/L"6.22/UE4CommandLine.txt");ownedCommand<<"owned-command-fixture";}
 for(const auto& name:{L"UE4CommandLine.txt",L"../../../UE4CommandLine.txt",L"G:\\UE4CommandLine.txt"}){
  handle=API(CreateFile2)(name,GENERIC_READ,FILE_SHARE_READ,OPEN_EXISTING,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Native command-file alias did not open the real launcher-owned file");read=0;Check(ReadFile(handle,bytes,sizeof(bytes),&read,nullptr)&&std::string(bytes,read)=="owned-command-fixture","Native command-file alias read different bytes");CloseHandle(handle);
  Check(API(CreateFile2)(name,GENERIC_WRITE,0,CREATE_ALWAYS,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Native game could overwrite launcher-owned command file");
 }
 // Native-image literal T:\\Logs/Config/Settings aliases, scoped to Saved only.
 for(const auto& leaf:{L"Logs",L"Config",L"Settings"}){
  std::filesystem::create_directories(data/savedRelative/leaf);auto title=std::wstring(L"T:\\")+leaf+L"\\owned.txt";
  handle=API(CreateFileW)(title.c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"Observed native title-write subtree did not map to Saved");Check(WriteFile(handle,"title-save",10,&wrote,nullptr)&&wrote==10,"Native title-write bytes failed");CloseHandle(handle);
  std::ifstream actualTitle(data/savedRelative/leaf/L"owned.txt");std::string actualText;actualTitle>>actualText;Check(actualText=="title-save","Native title-write data did not persist in scoped Saved directory");
 }
 Check(API(CreateFileW)(L"T:\\Unrelated\\outside.txt",GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Native title alias became unrestricted");
 Check(API(CreateFileW)(L"T:\\Logs\\..\\..\\outside.txt",GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Native title alias traversal escaped Saved");
 // Native Xbox main-image CreateFile2, SetFileAttributesW and MoveFileExW.
 CREATEFILE2_EXTENDED_PARAMETERS extra={};extra.dwSize=sizeof(extra);extra.dwFileAttributes=FILE_ATTRIBUTE_NORMAL;
 handle=API(CreateFile2)(logical.c_str(),GENERIC_READ,FILE_SHARE_READ,OPEN_EXISTING,&extra);Check(handle!=INVALID_HANDLE_VALUE,"Native CreateFile2 did not open verified content");read=0;Check(ReadFile(handle,bytes,sizeof(bytes),&read,nullptr)&&std::string(bytes,read)=="owned-data-fixture","Native CreateFile2 read different bytes");CloseHandle(handle);
 extra.dwFileFlags=FILE_FLAG_DELETE_ON_CLOSE;
 Check(API(CreateFile2)(logical.c_str(),GENERIC_READ,FILE_SHARE_READ,OPEN_EXISTING,&extra)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"Native CreateFile2 admitted content delete-on-close");
 Check(API(CreateFileW)(logical.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,FILE_FLAG_DELETE_ON_CLOSE,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"CreateFileW admitted content delete-on-close");
 extra.dwFileFlags=0;auto nativeSaved=package/savedRelative/L"native-save.txt";handle=API(CreateFile2)(nativeSaved.c_str(),GENERIC_WRITE,0,CREATE_ALWAYS,&extra);Check(handle!=INVALID_HANDLE_VALUE,"Native CreateFile2 could not create Saved data");Check(WriteFile(handle,"native-saved",12,&wrote,nullptr)&&wrote==12,"Native save bytes failed");CloseHandle(handle);
 Check(API(SetFileAttributesW)(nativeSaved.c_str(),FILE_ATTRIBUTE_HIDDEN),"Native Saved attributes operation failed");WIN32_FILE_ATTRIBUTE_DATA nativeAttrs={};Check(GetFileAttributesExW((data/savedRelative/L"native-save.txt").c_str(),GetFileExInfoStandard,&nativeAttrs)&&(nativeAttrs.dwFileAttributes&FILE_ATTRIBUTE_HIDDEN),"Native Saved attributes did not persist");
 auto renamed=package/savedRelative/L"renamed.txt";Check(API(MoveFileExW)(nativeSaved.c_str(),renamed.c_str(),0),"Native Saved rename failed");Check(!std::filesystem::exists(data/savedRelative/L"native-save.txt")&&std::filesystem::exists(data/savedRelative/L"renamed.txt"),"Native Saved rename did not move real file");
 std::ifstream nativeRead(data/savedRelative/L"renamed.txt");std::string nativeText;nativeRead>>nativeText;Check(nativeText=="native-saved","Native rename changed Saved bytes");nativeRead.close();
 Check(!API(MoveFileExW)(logical.c_str(),renamed.c_str(),MOVEFILE_REPLACE_EXISTING)&&GetLastError()==ERROR_ACCESS_DENIED,"Native rename removed verified content");
 Check(!API(MoveFileExW)(renamed.c_str(),logical.c_str(),MOVEFILE_REPLACE_EXISTING)&&GetLastError()==ERROR_ACCESS_DENIED,"Native rename replaced verified content");
 Check(!API(SetFileAttributesW)(logical.c_str(),FILE_ATTRIBUTE_NORMAL)&&GetLastError()==ERROR_ACCESS_DENIED,"Native attributes altered verified content");
 std::cout<<"PASS native main-image CreateFile2/read/write, Saved attributes and rename preserve actual bytes; content mutation/delete-on-close denied.\n";
 // Reproduce the SDK's actual known-folder/Speech Graphics/Carnival route.
 // The fixture uses real files and directories, never manufactured status.
 auto sdk=userLocal/L"Speech Graphics";auto carnival=sdk/L"Carnival";
 Check(API(GetFileAttributesW)(carnival.c_str())==INVALID_FILE_ATTRIBUTES&&GetLastError()==ERROR_ACCESS_DENIED,"Fixture did not reproduce SDK known-folder denial");
 Check(ConfigureDataFilesSpeechGraphics(userLocal.c_str()),"Scoped Speech Graphics storage configuration failed");
 auto sdkAttributes=API(GetFileAttributesW)(sdk.c_str());Check(sdkAttributes!=INVALID_FILE_ATTRIBUTES&&(sdkAttributes&FILE_ATTRIBUTE_DIRECTORY),"Actual scoped SDK root was not created");
 Check(API(GetFileAttributesW)(carnival.c_str())==INVALID_FILE_ATTRIBUTES&&GetLastError()==ERROR_FILE_NOT_FOUND,"Absent SDK child did not retain real not-found status");
 Check(API(CreateDirectoryW)(carnival.c_str(),nullptr),"SDK child directory creation did not persist");
 auto sdkFile=carnival/L"owned-cache.dat";handle=API(CreateFileW)(sdkFile.c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr);Check(handle!=INVALID_HANDLE_VALUE,"SDK data write failed");DWORD sdkWrote=0;Check(WriteFile(handle,"sdk-owned-data",14,&sdkWrote,nullptr)&&sdkWrote==14,"SDK data write bytes failed");CloseHandle(handle);
 std::ifstream sdkRead(data/L"6.22/FortniteGame/Saved/Speech Graphics/Carnival/owned-cache.dat");std::string sdkText;sdkRead>>sdkText;Check(sdkText=="sdk-owned-data"&&!std::filesystem::exists(sdkFile),"SDK route escaped app data or returned wrong bytes");
 Check(API(CreateFileW)((carnival/L"outside.dll").c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,0,nullptr)==INVALID_HANDLE_VALUE&&GetLastError()==ERROR_ACCESS_DENIED,"SDK route admitted executable mutation");
 Check(API(GetFileAttributesW)((userLocal/L"Speech Graphics/../Unrelated").c_str())==INVALID_FILE_ATTRIBUTES&&GetLastError()==ERROR_ACCESS_DENIED,"SDK route escaped its exact subtree");
 Check(ConfigureDataFilesSpeechGraphics(userLocal.c_str())&&!ConfigureDataFilesSpeechGraphics((root/L"DifferentUser").c_str()),"SDK alias could change identity after configuration");
 std::cout<<"PASS reproduced original SDK status denial; configured real scoped SDK root, missing child, directory creation and actual private persisted bytes; host-user writes, executable writes and traversal remain denied.\n";
 // Evidence must report the real denied path/error while retaining its API result
 // and LastError, including a sink that itself changes LastError.
 ConfigureDataFilesFailureLogger(Failure);auto denied=root/L"UnrelatedPrivatePath/owned.txt";
 Check(API(GetFileAttributesW)(denied.c_str())==INVALID_FILE_ATTRIBUTES&&GetLastError()==ERROR_ACCESS_DENIED,"Private failure sink changed denied metadata behavior");
 Check(failureCount==1&&failureError==ERROR_ACCESS_DENIED&&failurePath==denied.native(),"Private failure sink lost exact operation evidence");
 Check(API(GetFileAttributesW)(logical.c_str())!=INVALID_FILE_ATTRIBUTES&&failureCount==1,"Successful metadata request was logged as a failure");ConfigureDataFilesFailureLogger(nullptr);
 std::cout<<"PASS production data route: actual LocalState read/write/find, registered installed-code metadata, executable write rejection and traversal rejection. No game/Xbox execution.\n";return 0;
 }catch(const std::exception& e){std::cerr<<"FAIL "<<e.what()<<"\n";return 1;}}
