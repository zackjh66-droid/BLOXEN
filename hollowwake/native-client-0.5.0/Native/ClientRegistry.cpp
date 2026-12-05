#include "ClientRegistry.h"
#include "../../runtime-native-route/NativeSystem.h"
#include <collection.h>
#include <agile.h>
#include <map>
#include <mutex>
#include <string>
#include <vector>
#include <cstring>
#include <cwchar>

namespace {
using namespace Windows::Storage;
using Windows::Foundation::Collections::IPropertySet;
Platform::Agile<IPropertySet> settings;
std::recursive_mutex gate;
struct Key {REGSAM rights;};
std::map<ULONG_PTR,Key> keys;
ULONG_PTR nextKey=0x4847520000000000ULL;
const wchar_t* const identifierPath=L"Software\\Epic Games\\Unreal Engine\\Identifiers";
LSTATUS WinError(Platform::Exception^ e){auto h=e->HResult;return HRESULT_FACILITY(h)==FACILITY_WIN32?HRESULT_CODE(h):ERROR_WRITE_FAULT;}
Platform::String^ Text(const std::wstring& s){return ref new Platform::String(s.c_str());}
bool Target(HKEY key,LPCWSTR sub){return key==HKEY_CURRENT_USER&&sub&&(!_wcsicmp(sub,identifierPath)||!_wcsicmp(sub,L"Software\\Epic Games\\Unreal Engine/Identifiers"));}
bool Private(HKEY key){return (reinterpret_cast<ULONG_PTR>(key)&0xffffff0000000000ULL)==0x4847520000000000ULL;}
LSTATUS Name(LPCWSTR name,std::wstring& out){
 std::wstring s=name?name:L"";if(s.size()>255)return ERROR_INVALID_PARAMETER;
 if(s.empty()){out=L"v:";return ERROR_SUCCESS;}
 int n=LCMapStringEx(LOCALE_NAME_INVARIANT,LCMAP_LOWERCASE,s.c_str(),static_cast<int>(s.size()),nullptr,0,nullptr,nullptr,0);
 if(!n)return GetLastError();std::wstring lower(n,L'\0');
 if(!LCMapStringEx(LOCALE_NAME_INVARIANT,LCMAP_LOWERCASE,s.c_str(),static_cast<int>(s.size()),&lower[0],n,nullptr,nullptr,0))return GetLastError();
 out=L"v:"+lower;return ERROR_SUCCESS;
}
LSTATUS Exists(bool& exists){auto v=settings.Get();if(!v)return ERROR_INVALID_STATE;try{exists=v->HasKey(L"key-exists");return ERROR_SUCCESS;}catch(Platform::Exception^ e){return WinError(e);}}
LSTATUS Read(LPCWSTR name,DWORD& type,std::vector<BYTE>& bytes){
 auto v=settings.Get();if(!v)return ERROR_INVALID_STATE;
 std::wstring key;auto e=Name(name,key);if(e)return e;
 try{
  if(!v->HasKey(Text(key)))return ERROR_FILE_NOT_FOUND;
  auto value=dynamic_cast<Platform::String^>(v->Lookup(Text(key)));if(!value)return ERROR_BADDB;
  std::wstring s(value->Data(),value->Length());if(s.size()<9||s[8]!=L':'||(s.size()-9)%2)return ERROR_BADDB;
  auto hex=[](wchar_t c)->int{return c>=L'0'&&c<=L'9'?c-L'0':c>=L'a'&&c<=L'f'?c-L'a'+10:-1;};
  type=0;for(size_t i=0;i<8;++i){auto n=hex(s[i]);if(n<0)return ERROR_BADDB;type=(type<<4)|n;}
  bytes.clear();for(size_t i=9;i<s.size();i+=2){int a=hex(s[i]),b=hex(s[i+1]);if(a<0||b<0)return ERROR_BADDB;bytes.push_back(static_cast<BYTE>((a<<4)|b));}
  return ERROR_SUCCESS;
 }catch(Platform::Exception^ e){return WinError(e);}
}
LSTATUS Access(HKEY key,REGSAM right){auto i=keys.find(reinterpret_cast<ULONG_PTR>(key));if(i==keys.end())return ERROR_INVALID_HANDLE;return (i->second.rights&right)==right?ERROR_SUCCESS:ERROR_ACCESS_DENIED;}
LSTATUS Open(REGSAM rights,PHKEY result){
 if(!result)return ERROR_INVALID_PARAMETER;*result=nullptr;
 if((rights&KEY_WOW64_32KEY)&&(rights&KEY_WOW64_64KEY))return ERROR_INVALID_PARAMETER;
 constexpr REGSAM allowed=KEY_ALL_ACCESS|KEY_WOW64_32KEY|KEY_WOW64_64KEY;
 if(rights&~allowed)return ERROR_ACCESS_DENIED;
 if(nextKey==0x484752ffffffffffULL)return ERROR_TOO_MANY_OPEN_FILES;
 auto value=++nextKey;keys.emplace(value,Key{rights});*result=reinterpret_cast<HKEY>(value);return ERROR_SUCCESS;
}
template<class T>T Native(const char* name){
 // The actual already-loaded/system provider, not a writable-directory DLL.
 static HMODULE module=[](){using Load=HMODULE(WINAPI*)(LPCWSTR,HANDLE,DWORD);auto p=reinterpret_cast<Load>(Hollowwake::ResolveNativeSystemImport("kernel32.dll","LoadLibraryExW"));return p?p(L"advapi32.dll",nullptr,0x800):nullptr;}();
 return reinterpret_cast<T>(module?GetProcAddress(module,name):nullptr);
}
LSTATUS WINAPI Create(HKEY root,LPCWSTR sub,DWORD reserved,LPWSTR cls,DWORD options,REGSAM rights,LPSECURITY_ATTRIBUTES security,PHKEY result,LPDWORD disposition){
 std::lock_guard<std::recursive_mutex> lock(gate);
 if(Target(root,sub)||(Private(root)&&(!sub||!*sub))){
  if(result)*result=nullptr;if(reserved||cls||security||options!=REG_OPTION_NON_VOLATILE)return ERROR_NOT_SUPPORTED;
  if(Private(root)){auto e=Access(root,0);if(e)return e;}
  if(!settings.Get())return ERROR_INVALID_STATE;
  bool existed=false;auto e=Exists(existed);if(e)return e;e=Open(rights,result);if(e)return e;
  try{settings.Get()->Insert(L"key-exists",ref new Platform::String(L"1"));if(disposition)*disposition=existed?REG_OPENED_EXISTING_KEY:REG_CREATED_NEW_KEY;return ERROR_SUCCESS;}
  catch(Platform::Exception^ error){keys.erase(reinterpret_cast<ULONG_PTR>(*result));*result=nullptr;return WinError(error);}
 }
 if(Private(root))return ERROR_NOT_SUPPORTED;
 auto p=Native<ClientRegCreate>("RegCreateKeyExW");return p?p(root,sub,reserved,cls,options,rights,security,result,disposition):ERROR_PROC_NOT_FOUND;
}
LSTATUS WINAPI OpenW(HKEY root,LPCWSTR sub,DWORD options,REGSAM rights,PHKEY result){
 std::lock_guard<std::recursive_mutex> lock(gate);
 if(Target(root,sub)||(Private(root)&&(!sub||!*sub))){if(result)*result=nullptr;if(options)return ERROR_INVALID_PARAMETER;if(Private(root)&&Access(root,0))return ERROR_INVALID_HANDLE;bool exists=false;auto error=Exists(exists);if(error)return error;return exists?Open(rights,result):ERROR_FILE_NOT_FOUND;}
 if(Private(root))return ERROR_FILE_NOT_FOUND;
 auto p=Native<ClientRegOpen>("RegOpenKeyExW");return p?p(root,sub,options,rights,result):ERROR_PROC_NOT_FOUND;
}
LSTATUS WINAPI Close(HKEY key){std::lock_guard<std::recursive_mutex> lock(gate);if(Private(key))return keys.erase(reinterpret_cast<ULONG_PTR>(key))?ERROR_SUCCESS:ERROR_INVALID_HANDLE;auto p=Native<ClientRegClose>("RegCloseKey");return p?p(key):ERROR_PROC_NOT_FOUND;}
LSTATUS WINAPI Query(HKEY key,LPCWSTR name,LPDWORD reserved,LPDWORD type,LPBYTE data,LPDWORD count){
 std::lock_guard<std::recursive_mutex> lock(gate);if(!Private(key)){auto p=Native<ClientRegQuery>("RegQueryValueExW");return p?p(key,name,reserved,type,data,count):ERROR_PROC_NOT_FOUND;}
 if(reserved||(!count&&data))return ERROR_INVALID_PARAMETER;auto e=Access(key,KEY_QUERY_VALUE);if(e)return e;DWORD t;std::vector<BYTE> bytes;e=Read(name,t,bytes);if(e)return e;
 // RegQueryValueEx permits type/existence-only queries when both data and size are null.
 if(type)*type=t;if(!count)return ERROR_SUCCESS;auto capacity=*count;*count=static_cast<DWORD>(bytes.size());if(!data)return ERROR_SUCCESS;if(capacity<bytes.size())return ERROR_MORE_DATA;if(!bytes.empty())std::memcpy(data,bytes.data(),bytes.size());return ERROR_SUCCESS;
}
LSTATUS WINAPI Set(HKEY key,LPCWSTR name,DWORD reserved,DWORD type,const BYTE* data,DWORD count){
 std::lock_guard<std::recursive_mutex> lock(gate);if(!Private(key)){auto p=Native<ClientRegSet>("RegSetValueExW");return p?p(key,name,reserved,type,data,count):ERROR_PROC_NOT_FOUND;}
 if(reserved||(!data&&count))return ERROR_INVALID_PARAMETER;auto e=Access(key,KEY_SET_VALUE);if(e)return e;
 // LocalSettings has a real per-setting size quota. Keep the encoded value
 // below it and return a storage failure rather than report an unsaved write.
 if(count>1024)return ERROR_NOT_ENOUGH_MEMORY;
 std::wstring valueName;e=Name(name,valueName);if(e)return e;
 const wchar_t hex[]=L"0123456789abcdef";std::wstring encoded(8,L'0');for(unsigned i=0;i<8;++i)encoded[7-i]=hex[(type>>(i*4))&15];encoded+=L':';
 for(DWORD i=0;i<count;++i){encoded+=hex[data[i]>>4];encoded+=hex[data[i]&15];}
 try{settings.Get()->Insert(Text(valueName),Text(encoded));return ERROR_SUCCESS;}catch(Platform::Exception^ error){return WinError(error);}
}
LSTATUS WINAPI Erase(HKEY key,LPCWSTR name){
 std::lock_guard<std::recursive_mutex> lock(gate);if(!Private(key)){auto p=Native<ClientRegErase>("RegDeleteValueW");return p?p(key,name):ERROR_PROC_NOT_FOUND;}
 auto e=Access(key,KEY_SET_VALUE);if(e)return e;std::wstring valueName;e=Name(name,valueName);if(e)return e;
 try{auto v=settings.Get();if(!v->HasKey(Text(valueName)))return ERROR_FILE_NOT_FOUND;v->Remove(Text(valueName));return ERROR_SUCCESS;}catch(Platform::Exception^ error){return WinError(error);}
}
}
HRESULT InitializeClientRegistry(){std::lock_guard<std::recursive_mutex> lock(gate);try{settings=ApplicationData::Current->LocalSettings->CreateContainer(L"HollowwakeClient621Registry",ApplicationDataCreateDisposition::Always)->Values;return S_OK;}catch(Platform::Exception^ e){return e->HResult;}}
void* ResolveClientRegistryImport(const char* module,const char* symbol){
 if(!module||!symbol||_stricmp(module,"advapi32.dll"))return nullptr;
 #define API(name,fn) if(!strcmp(symbol,name))return reinterpret_cast<void*>(&fn)
 API("RegCreateKeyExW",Create);API("RegOpenKeyExW",OpenW);API("RegQueryValueExW",Query);API("RegSetValueExW",Set);API("RegCloseKey",Close);API("RegDeleteValueW",Erase);
 #undef API
 return Native<void*>(symbol);
}
