#include "SoloPlayground621.h"
#include "Engine621Reflection.h"
#include "SoloLoginReadiness.h"
#include "StartupImport.h"
#include <atomic>
#include <fstream>
#include <algorithm>
#include <fileapifromapp.h>
namespace {
using namespace Hollowwake::Solo621;
using Peek=BOOL(WINAPI*)(LPMSG,HWND,UINT,UINT,UINT);
static Peek originalPeek=nullptr;
static bool CopyBytes(const void* source,void* destination,SIZE_T bytes){
 __try{std::memcpy(destination,source,bytes);return true;}
 __except(EXCEPTION_EXECUTE_HANDLER){return false;}
}
static bool OriginalNameCopy(Address code,Address entry,void* destination){
 // The exact engine entry-copy API requires a NAME_SIZE (1024-character)
 // caller-owned buffer. This invokes original behavior, with no decoded seed,
 // table contents or cipher implementation copied into the launcher.
 __try{return reinterpret_cast<void*(*)(const void*,void*)>(code)(reinterpret_cast<const void*>(entry),destination)==destination;}
 __except(EXCEPTION_EXECUTE_HANDLER){return false;}
}
struct State {
 std::atomic<DWORD> thread{0};std::atomic<bool> active{false};
 ClientImageQuery query=nullptr;HMODULE image=nullptr;SIZE_T imageBytes=0;ClientImageLogger log=nullptr;
 std::wstring path;std::string prefix;std::uint64_t offset=0,next=0,deadline=0;LoginReadiness readiness;bool inside=false;
 static bool Read(void* context,Address at,void* out,std::size_t count){
  auto& self=*static_cast<State*>(context);if(!self.query)return false;
  auto* destination=static_cast<unsigned char*>(out);
  while(count){MEMORY_BASIC_INFORMATION page={};if(self.query(reinterpret_cast<void*>(at),&page,sizeof(page))!=sizeof(page)||page.State!=MEM_COMMIT||(page.Protect&(PAGE_GUARD|PAGE_NOACCESS)))return false;
   auto access=page.Protect&0xff;if(access!=PAGE_READONLY&&access!=PAGE_READWRITE&&access!=PAGE_WRITECOPY&&access!=PAGE_EXECUTE_READ&&access!=PAGE_EXECUTE_READWRITE&&access!=PAGE_EXECUTE_WRITECOPY)return false;
   auto start=reinterpret_cast<Address>(page.BaseAddress);if(at<start||at-start>=page.RegionSize)return false;
   auto bytes=(std::min)(count,page.RegionSize-(at-start));if(!CopyBytes(reinterpret_cast<void*>(at),destination,bytes))return false;count-=bytes;at+=bytes;destination+=bytes;
  }return true;
 }
 static bool Name(void* context,Address entry,bool wide,std::string& result){
  auto& self=*static_cast<State*>(context);result.clear();
  // Validated original engine-owned entries, on the original game thread.
  // Extra space is defensive; acceptance still requires a terminator within
  // the original NAME_SIZE limit. No caller can supply a name or code pointer.
  if(wide){wchar_t buffer[2048]={};if(!OriginalNameCopy(reinterpret_cast<Address>(self.image)+Profile::NameWide,entry,buffer))return false;
   for(unsigned i=0;i<1024;++i){auto ch=buffer[i];if(!ch)return true;if(ch<32||ch>126)return false;result.push_back(static_cast<char>(ch));}
  }else{char buffer[2048]={};if(!OriginalNameCopy(reinterpret_cast<Address>(self.image)+Profile::NameAnsi,entry,buffer))return false;
   for(unsigned i=0;i<1024;++i){auto ch=static_cast<unsigned char>(buffer[i]);if(!ch)return true;if(ch<32||ch>126)return false;result.push_back(static_cast<char>(ch));}
  }return false;
 }
 void Record(const std::string& value){if(log)log("SOLO621 "+value);}
 void Block(const std::string& why){active=false;Record("blocked="+why+"; no successful island load or player spawn inferred");}
 // Consume fresh bytes from only this app's current FortniteGame.log. Old log
 // bytes are excluded at arm time; rotation/truncation resets the parser.
 bool Consume(bool baseline){
  WIN32_FILE_ATTRIBUTE_DATA attributes={};if(!GetFileAttributesExFromAppW(path.c_str(),GetFileExInfoStandard,&attributes))return false;
  if(attributes.dwFileAttributes&(FILE_ATTRIBUTE_DIRECTORY|FILE_ATTRIBUTE_REPARSE_POINT)){Block("current game log is not a regular file");return false;}
  auto size=(static_cast<std::uint64_t>(attributes.nFileSizeHigh)<<32)|attributes.nFileSizeLow;
  if(size>64*1024*1024){Block("current game log exceeds 64 MiB read bound");return false;}
  std::ifstream input(path,std::ios::binary);if(!input)return false;
  std::string current(static_cast<std::size_t>((std::min)(size,std::uint64_t(256))),'\0');if(!current.empty()&&!input.read(&current[0],current.size()))return false;
  if(baseline){prefix=current;offset=size;return true;}
  bool changed=size<offset||(!prefix.empty()&&(current.size()<prefix.size()||current.compare(0,prefix.size(),prefix)!=0));
  if(changed){offset=0;readiness=LoginReadiness();}
  prefix=current;input.clear();input.seekg(static_cast<std::streamoff>(offset));
  char buffer[65536];auto count=static_cast<std::streamsize>((std::min)(size-offset,std::uint64_t(sizeof(buffer))));
  if(count>0){if(!input.read(buffer,count))return false;readiness.Feed(buffer,static_cast<std::size_t>(count));offset+=count;}
  return readiness.Ready();
 }
 void Tick(){
  if(!active.load()||GetCurrentThreadId()!=thread.load()||inside)return;
  auto now=GetTickCount64();if(now<next)return;next=now+500;
  if(now>deadline){Block("normal frontend login was not observed within ten minutes");return;}
  inside=true;
  struct Scope {bool& value;~Scope(){value=false;}} scope{inside};
  try{
   if(!Consume(false)){if(readiness.Failed())Block("original game reported login/fatal failure");return;}
   // All reflection and execution occurs on the original entry/game thread.
   // The game's own authentication, unique ID and spawn checks remain active.
   active=false;Record("normal-login-and-frontend-observed; validating original engine objects on game thread="+std::to_string(GetCurrentThreadId()));
   Reader reader{this,Read};Reflection engine(reader,reinterpret_cast<Address>(image),Name);std::string why;Address cdo=0,function=0,world=0,event=0;
   if(!engine.Initialize(why)||!engine.FindConsoleObjects(cdo,function,why)||!engine.ConsoleParameters(function,why)||!engine.FrontendWorld(world,why)||!engine.ProcessEvent(cdo,imageBytes,event,why)){Block(why);return;}
   MEMORY_BASIC_INFORMATION page={};if(query(reinterpret_cast<void*>(event),&page,sizeof(page))!=sizeof(page)||page.AllocationBase!=image||page.Type!=MEM_IMAGE||!(page.Protect&(PAGE_EXECUTE|PAGE_EXECUTE_READ|PAGE_EXECUTE_READWRITE|PAGE_EXECUTE_WRITECOPY))){Block("original dispatcher is not executable client-image memory");return;}
   // Fixed original local map and game mode. Never ?listen or external travel.
   static const wchar_t command[]=L"open /Game/Athena/Maps/Athena_Terrain?game=/Game/Athena/Athena_GameMode.Athena_GameMode_C";
   ConsoleArguments args{reinterpret_cast<void*>(world),{command,static_cast<std::int32_t>(sizeof(command)/sizeof(wchar_t)),static_cast<std::int32_t>(sizeof(command)/sizeof(wchar_t))},nullptr};
   Record("issuing-original-local-map-travel; identity/spawn checks retained; multiplayer disabled");
   using Dispatch=void(*)(void*,void*,void*);reinterpret_cast<Dispatch>(event)(reinterpret_cast<void*>(cdo),reinterpret_cast<void*>(function),&args);
   Record("original-travel-request-returned; terrain, pawn, movement and Playground gameplay remain unproven");
  }catch(const std::exception& e){Block(std::string("adapter exception: ")+e.what());}
 }
};
static State state;
BOOL WINAPI PeekAndTravel(LPMSG message,HWND window,UINT first,UINT last,UINT remove){
 auto result=originalPeek(message,window,first,last,remove);auto error=GetLastError();state.Tick();SetLastError(error);return result;
}
}
HRESULT PrepareSoloPlayground621(HMODULE image,SIZE_T bytes,ClientImageQuery query,const ClientCompilerImportCopy* copies,unsigned count,const wchar_t* path,ClientImageLogger log){
 if(!image||!bytes||!query||!path||!copies||!count||count>4096||originalPeek)return E_INVALIDARG;
 state.image=image;state.imageBytes=bytes;state.query=query;state.log=log;state.path=path;
 Reader reader{&state,State::Read};if(!ValidateReferences(reader,reinterpret_cast<Address>(image))||!ValidateNameDecoders(reader,reinterpret_cast<Address>(image))){state.Record("blocked=exact image or original name-copy methods differ before entry");return HRESULT_FROM_WIN32(ERROR_BAD_EXE_FORMAT);}
 // The signed conversion renames USER32 to HWU32. Preserve the exact measured
 // source/destination RVAs while matching that physical import descriptor.
 std::vector<ClientCompilerImportCopy> aliases(copies,copies+count);for(auto& item:aliases)if(!_stricmp(item.provider,"user32.dll"))item.provider="HWU32.dll";
 auto prior=QueryClientCrtImport(image,"HWU32.dll","PeekMessageW",aliases.data(),count);if(!prior)return HRESULT_FROM_WIN32(GetLastError());
 originalPeek=reinterpret_cast<Peek>(prior);
 state.Consume(true);state.deadline=GetTickCount64()+600000;
 if(!BindClientCrtImport(image,"HWU32.dll","PeekMessageW",prior,reinterpret_cast<void*>(&PeekAndTravel),aliases.data(),count)){auto error=GetLastError();originalPeek=nullptr;return HRESULT_FROM_WIN32(error?error:ERROR_GEN_FAILURE);}
 state.active=true;state.Record("armed; waiting for fresh original game login and FrontEnd; ordinary launch unaffected; no listener or matchmaking");return S_OK;
}
void ObserveSoloGameThread621(DWORD id){state.thread=id;}
void StopSoloPlayground621(){state.active=false;}
