#pragma once
#include "InstalledPackageAudit.h"
#include "PackageMetadataEvidence.h"
#include <ppltasks.h>
#include <cmath>
namespace Hollowwake {
using PackageProofLog=void(*)(const std::string&);
struct TrustedPackageRoots{std::array<PackageMetadataDigest,3> files{};unsigned payloadFiles=0;unsigned long long expires=0;};
inline unsigned long long PackageProofNow(){FILETIME ft;GetSystemTimeAsFileTime(&ft);ULARGE_INTEGER time;time.LowPart=ft.dwLowDateTime;time.HighPart=ft.dwHighDateTime;return (time.QuadPart-116444736000000000ULL)/10000;}
inline std::wstring PackageProofVersion(){auto v=Windows::ApplicationModel::Package::Current->Id->Version;return std::to_wstring(v.Major)+L"."+std::to_wstring(v.Minor)+L"."+std::to_wstring(v.Build)+L"."+std::to_wstring(v.Revision);}
inline bool ParsePackageReleaseProof(Windows::Data::Json::JsonObject^ proof,const std::wstring& version,const std::wstring& nonce,unsigned long long now,TrustedPackageRoots& result,unsigned* rejection=nullptr){
 unsigned failure=1;auto reject=[&](unsigned code){if(rejection)*rejection=code;return false;};
 try{
  if(proof->Size!=9)return reject(1);
  const wchar_t* names[]={L"policy",L"origin",L"build",L"family",L"version",L"nonce"};
  const std::wstring expected[]={L"hollowwake-package-integrity-v1",L"https://hollowwake.jihnjohn10.chatgpt.site",L"6.21-CL-4526925",L"Hollowwake.NativeClientExperiment_hhk4xxjdv8gbt",version,nonce};
  for(unsigned i=0;i<6;++i){failure=10+i;if(std::wstring(proof->GetNamedString(ref new Platform::String(names[i]))->Data())!=expected[i])return reject(failure);}
  failure=2;
  auto expiry=proof->GetNamedNumber(L"expires_at_ms"),count=proof->GetNamedNumber(L"payload_files");
  if(!std::isfinite(expiry)||std::floor(expiry)!=expiry||expiry<=static_cast<double>(now)||expiry>static_cast<double>(now+300000)||!std::isfinite(count)||std::floor(count)!=count||count<1||count>4096)return reject(2);
  auto files=proof->GetNamedArray(L"metadata");if(files->Size!=3)return reject(3);
  TrustedPackageRoots parsed;parsed.expires=static_cast<unsigned long long>(expiry);parsed.payloadFiles=static_cast<unsigned>(count);
  for(unsigned i=0;i<3;++i){failure=20+i;auto file=files->GetAt(i)->GetObject();if(file->Size!=3||file->GetNamedNumber(L"code")!=i+1)return reject(failure);auto bytes=file->GetNamedNumber(L"bytes");if(!std::isfinite(bytes)||std::floor(bytes)!=bytes||bytes<1||bytes>4*1024*1024)return reject(failure);
   std::wstring hex(file->GetNamedString(L"sha256")->Data());if(hex.size()!=64||hex.find_first_not_of(L"0123456789abcdef")!=std::wstring::npos)return reject(failure);
   auto digit=[](wchar_t c){return c<=L'9'?c-L'0':c-L'a'+10;};for(unsigned j=0;j<32;++j)parsed.files[i].hash[j]=static_cast<unsigned char>(digit(hex[j*2])*16+digit(hex[j*2+1]));parsed.files[i].bytes=static_cast<unsigned long long>(bytes);
  }
  result=parsed;return true;
 }catch(...){return reject(failure);}
}
// Owned parser fixtures exercise the production parser; no fixture authorizes
// launch and no caller can supply a proof to the real launch action.
inline bool PackageReleaseProofParserContract(){
 using namespace Windows::Data::Json;
 auto body=ref new JsonObject();auto now=PackageProofNow();const std::wstring version=L"0.6.31.0",nonce(32,L'a');
 body->Insert(L"policy",JsonValue::CreateStringValue(L"hollowwake-package-integrity-v1"));body->Insert(L"origin",JsonValue::CreateStringValue(L"https://hollowwake.jihnjohn10.chatgpt.site"));body->Insert(L"build",JsonValue::CreateStringValue(L"6.21-CL-4526925"));body->Insert(L"family",JsonValue::CreateStringValue(L"Hollowwake.NativeClientExperiment_hhk4xxjdv8gbt"));body->Insert(L"version",JsonValue::CreateStringValue(L"0.6.31.0"));body->Insert(L"nonce",JsonValue::CreateStringValue(ref new Platform::String(nonce.c_str())));body->Insert(L"expires_at_ms",JsonValue::CreateNumberValue(static_cast<double>(now+240000)));body->Insert(L"payload_files",JsonValue::CreateNumberValue(76));
 auto files=ref new JsonArray();for(unsigned i=0;i<3;++i){auto f=ref new JsonObject();f->Insert(L"code",JsonValue::CreateNumberValue(i+1));f->Insert(L"bytes",JsonValue::CreateNumberValue(3));f->Insert(L"sha256",JsonValue::CreateStringValue(L"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"));files->Append(f);}body->Insert(L"metadata",files);
 TrustedPackageRoots parsed;if(!ParsePackageReleaseProof(body,version,nonce,now,parsed)||parsed.payloadFiles!=76||parsed.files[0].bytes!=3||parsed.files[0].hash[0]!=0xba)return false;
 auto reject=[&](JsonObject^ changed){TrustedPackageRoots unused;return !ParsePackageReleaseProof(changed,version,nonce,now,unused);};
 for(const auto field:{L"origin",L"family",L"build",L"version",L"nonce",L"policy"}){auto b=JsonObject::Parse(body->Stringify());b->Insert(ref new Platform::String(field),JsonValue::CreateStringValue(L"wrong"));if(!reject(b))return false;}
 for(const auto value:{static_cast<double>(now-1),static_cast<double>(now+300001),1.5}){auto b=JsonObject::Parse(body->Stringify());b->Insert(L"expires_at_ms",JsonValue::CreateNumberValue(value));if(!reject(b))return false;}
 for(const auto value:{0.0,4097.0,1.5}){auto b=JsonObject::Parse(body->Stringify());b->Insert(L"payload_files",JsonValue::CreateNumberValue(value));if(!reject(b))return false;}
 {auto b=JsonObject::Parse(body->Stringify());b->Insert(L"extra",JsonValue::CreateStringValue(L"rejected"));if(!reject(b))return false;}
 for(unsigned test=0;test<4;++test){auto b=JsonObject::Parse(body->Stringify());auto f=b->GetNamedArray(L"metadata")->GetAt(0)->GetObject();if(test==0)f->Insert(L"sha256",JsonValue::CreateStringValue(L"https://invalid/"));if(test==1)f->Insert(L"code",JsonValue::CreateNumberValue(2));if(test==2)f->Insert(L"bytes",JsonValue::CreateNumberValue(4194305));if(test==3)f->Insert(L"raw",JsonValue::CreateStringValue(L"rejected"));if(!reject(b))return false;}
 return true;
}
inline HRESULT VerifyPublishedPackageIntegrity(PackageProofLog log){
 try{
  if(log)log("NATIVE_DIAGNOSTIC code=930");
  BYTE random[16];if(BCryptGenRandom(nullptr,random,sizeof(random),BCRYPT_USE_SYSTEM_PREFERRED_RNG)<0)return E_FAIL;
  const wchar_t hex[]=L"0123456789abcdef";std::wstring nonce;for(auto v:random){nonce+=hex[v>>4];nonce+=hex[v&15];}
  const auto version=PackageProofVersion();auto filter=ref new Windows::Web::Http::Filters::HttpBaseProtocolFilter();filter->AllowAutoRedirect=false;filter->CookieUsageBehavior=Windows::Web::Http::Filters::HttpCookieUsageBehavior::NoCookies;
  auto client=ref new Windows::Web::Http::HttpClient(filter);auto uri=ref new Windows::Foundation::Uri(ref new Platform::String((L"https://hollowwake.jihnjohn10.chatgpt.site/client621/package-integrity?version="+version+L"&nonce="+nonce).c_str()));
  auto request=ref new Windows::Web::Http::HttpRequestMessage(Windows::Web::Http::HttpMethod::Get,uri);
  auto cancellation=concurrency::cancellation_token_source();Windows::Foundation::TimeSpan timeout;timeout.Duration=20LL*10000000;
  auto pending=client->SendRequestAsync(request,Windows::Web::Http::HttpCompletionOption::ResponseContentRead);
  auto timer=Windows::System::Threading::ThreadPoolTimer::CreateTimer(ref new Windows::System::Threading::TimerElapsedHandler([cancellation](Windows::System::Threading::ThreadPoolTimer^)mutable{cancellation.cancel();}),timeout);
  Windows::Web::Http::HttpResponseMessage^ response=nullptr;try{response=concurrency::create_task(pending,cancellation.get_token()).get();}catch(...){timer->Cancel();throw;}timer->Cancel();
  if(response->StatusCode!=Windows::Web::Http::HttpStatusCode::Ok){if(log)log("NATIVE_DIAGNOSTIC code=936 total="+std::to_string(static_cast<unsigned>(response->StatusCode)));return E_ACCESSDENIED;}
  auto text=concurrency::create_task(response->Content->ReadAsStringAsync()).get();if(text->Length()>8192)return E_ACCESSDENIED;
  TrustedPackageRoots roots;unsigned rejection=0;if(!ParsePackageReleaseProof(Windows::Data::Json::JsonObject::Parse(text),version,nonce,PackageProofNow(),roots,&rejection)){if(log)log("NATIVE_DIAGNOSTIC code=931 error="+std::to_string(rejection));return E_ACCESSDENIED;}
  if(log)log("NATIVE_DIAGNOSTIC code=931");
  const auto location=Windows::ApplicationModel::Package::Current->InstalledLocation->Path;const std::wstring root(location->Data());
  const wchar_t* files[]={L"AppxBlockMap.xml",L"AppxSignature.p7x",L"AppxMetadata\\CodeIntegrity.cat"};
  if(!MatchPackageReleaseFiles(roots.files,[&](unsigned i){return ReadPackageMetadataDigest(root+L"\\"+files[i]);})){if(log)log("NATIVE_DIAGNOSTIC code=932");return TRUST_E_BAD_DIGEST;}
  auto quiet=[](const std::string&){};auto output=log?log:+quiet;
  if(!AuditInstalledPackage(output,roots.payloadFiles,&roots.files[0].hash)){if(log)log("NATIVE_DIAGNOSTIC code=933");return TRUST_E_BAD_DIGEST;}
  if(roots.expires<=PackageProofNow()||!Windows::ApplicationModel::Package::Current->Status->VerifyIsOK()||PackageProofVersion()!=version){if(log)log("NATIVE_DIAGNOSTIC code=935");return E_ACCESSDENIED;}
  if(log)log("NATIVE_DIAGNOSTIC code=934 total="+std::to_string(roots.payloadFiles));return S_OK;
 }catch(Platform::Exception^ error){if(log)log("NATIVE_DIAGNOSTIC code=937 HRESULT="+std::to_string(static_cast<long>(error->HResult)));return error->HResult;}
 catch(...){if(log)log("NATIVE_DIAGNOSTIC code=938");return E_FAIL;}
}
}
