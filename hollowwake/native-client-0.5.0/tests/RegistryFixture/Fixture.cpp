#include "../../Native/ClientRegistry.h"
#include <collection.h>
#include <windows.h>
#include <string>
#include <fstream>
#include <cstring>
#include <stdexcept>
#include <vector>
using namespace Windows::ApplicationModel::Core;
using namespace Windows::UI::Core;
using namespace Windows::Storage;
static void Require(bool value,const char* why){if(!value)throw std::runtime_error(why);}
template<class T>T Api(const char* name){auto p=ResolveClientRegistryImport("advapi32.dll",name);Require(p!=nullptr,name);return reinterpret_cast<T>(p);}
static void Check(){
 auto create=Api<ClientRegCreate>("RegCreateKeyExW");auto open=Api<ClientRegOpen>("RegOpenKeyExW");auto close=Api<ClientRegClose>("RegCloseKey");auto set=Api<ClientRegSet>("RegSetValueExW");auto query=Api<ClientRegQuery>("RegQueryValueExW");auto erase=Api<ClientRegErase>("RegDeleteValueW");
 auto values=ApplicationData::Current->LocalSettings->Values;
 bool second=values->HasKey(L"fixture-written");HKEY key=nullptr;DWORD disposition=0;
 const wchar_t* path=L"Software\\Epic Games\\Unreal Engine/Identifiers";
 const wchar_t sample[]=L"6ce62100-0000-4000-8000-000000000037";
 DWORD type=0,bytes=0;
 if(second){
  Require(open(HKEY_CURRENT_USER,path,0,KEY_READ,&key)==ERROR_SUCCESS,"cross-process reopen");
  Require(query(key,L"machineid",nullptr,&type,nullptr,&bytes)==ERROR_SUCCESS&&type==REG_SZ&&bytes==sizeof(sample),"cross-process type and byte count");
  wchar_t buffer[80]={};DWORD capacity=sizeof(buffer);Require(query(key,L"MachineId",nullptr,&type,reinterpret_cast<BYTE*>(buffer),&capacity)==ERROR_SUCCESS&&!wcscmp(buffer,sample),"cross-process exact persisted data");
  Require(set(key,L"MachineId",0,REG_SZ,reinterpret_cast<const BYTE*>(sample),sizeof(sample))==ERROR_ACCESS_DENIED,"read-only rights");Require(close(key)==ERROR_SUCCESS,"close persisted key");
 }else{
  Require(create(HKEY_CURRENT_USER,path,0,nullptr,0,KEY_READ|KEY_WRITE,nullptr,&key,&disposition)==ERROR_SUCCESS&&disposition==REG_CREATED_NEW_KEY,"real first key creation");
  Require(query(key,L"MachineId",nullptr,&type,nullptr,&bytes)==ERROR_FILE_NOT_FOUND,"missing value must fail");
  Require(set(key,L"MachineId",0,REG_SZ,reinterpret_cast<const BYTE*>(sample),sizeof(sample))==ERROR_SUCCESS,"persist real value");
  BYTE shortBuffer[2]={7,9};bytes=sizeof(shortBuffer);Require(query(key,L"MACHINEID",nullptr,&type,shortBuffer,&bytes)==ERROR_MORE_DATA&&bytes==sizeof(sample)&&shortBuffer[0]==7&&shortBuffer[1]==9,"short buffer byte count without overwrite");
  Require(query(key,L"MachineId",nullptr,&type,nullptr,nullptr)==ERROR_SUCCESS&&type==REG_SZ,"documented type-only query without size pointer");
  Require(query(key,L"MachineId",nullptr,nullptr,nullptr,nullptr)==ERROR_SUCCESS,"documented existence-only query");
  Require(query(key,L"absent",nullptr,nullptr,nullptr,nullptr)==ERROR_FILE_NOT_FOUND,"existence query must actually read stored data");
  Require(query(key,L"MachineId",nullptr,&type,shortBuffer,nullptr)==ERROR_INVALID_PARAMETER,"data buffer requires size pointer");
  std::vector<BYTE> tooBig(1025);Require(set(key,L"too-big",0,REG_BINARY,tooBig.data(),static_cast<DWORD>(tooBig.size()))==ERROR_NOT_ENOUGH_MEMORY,"real storage size bound");
  Require(set(key,L"scratch",0,REG_BINARY,shortBuffer,2)==ERROR_SUCCESS&&erase(key,L"scratch")==ERROR_SUCCESS&&erase(key,L"scratch")==ERROR_FILE_NOT_FOUND,"delete actual stored value");
  Require(close(key)==ERROR_SUCCESS&&close(key)==ERROR_INVALID_HANDLE,"closed handle must fail");
  values->Insert(L"fixture-written",ref new Platform::String(L"yes"));
 }
 std::wstring log=std::wstring(ApplicationData::Current->LocalFolder->Path->Data())+L"\\registry-result.txt";
 std::ofstream output(log,std::ios::app);output<<(second?"PASS second process: exact persistent identifier; rights enforced":"PASS first process: real storage; buffer/type/delete/quota/handle failures")<<"\n";
}
static void WriteWorkerFailure(const std::string& text){std::ofstream output(std::wstring(ApplicationData::Current->LocalFolder->Path->Data())+L"\\registry-result.txt",std::ios::app);output<<"FAIL "<<text<<"\n";}
static DWORD WINAPI GameWorker(void*){
 // Same native worker boundary as the game; do not initialize COM on it.
 try{Check();return 0;}catch(Platform::Exception^ e){WriteWorkerFailure("WinRT HRESULT "+std::to_string(e->HResult));}catch(const std::exception& e){WriteWorkerFailure(e.what());}return 1;
}
ref class View sealed:Windows::ApplicationModel::Core::IFrameworkView {
 CoreWindow^ window;
public:
 virtual void Initialize(CoreApplicationView^ view){}
 virtual void SetWindow(CoreWindow^ value){window=value;}
 virtual void Load(Platform::String^ value){}
 virtual void Run(){
  try{
   window->Activate();Require(SUCCEEDED(InitializeClientRegistry()),"configure on application UI thread");
   auto worker=CreateThread(nullptr,0,&GameWorker,nullptr,0,nullptr);Require(worker!=nullptr,"real native worker creation");
   DWORD wait=WAIT_TIMEOUT;for(unsigned ticks=0;ticks<2000&&wait==WAIT_TIMEOUT;++ticks){wait=WaitForSingleObjectEx(worker,10,FALSE);window->Dispatcher->ProcessEvents(CoreProcessEventsOption::ProcessAllIfPresent);}
   CloseHandle(worker);Require(wait==WAIT_OBJECT_0,"native storage worker completion");
  }catch(Platform::Exception^ e){WriteFailure("WinRT HRESULT "+std::to_string(e->HResult));}catch(const std::exception& e){WriteFailure(e.what());}
  CoreApplication::Exit();
 }
 virtual void Uninitialize(){}
private:
 void WriteFailure(const std::string& text){std::ofstream output(std::wstring(ApplicationData::Current->LocalFolder->Path->Data())+L"\\registry-result.txt",std::ios::app);output<<"FAIL "<<text<<"\n";}
};
ref class Source sealed:IFrameworkViewSource {public:virtual IFrameworkView^ CreateView(){return ref new View();}};
[Platform::MTAThread] int main(Platform::Array<Platform::String^>^){CoreApplication::Run(ref new Source());}
