#pragma once
#include <ppltasks.h>
#include <windows.h>
#include <bcrypt.h>
#include <string>
#include <cmath>
#include <thread>
#include <chrono>
#include "InstalledPackageAudit.h"
#include "PackageMetadataEvidence.h"
#include "ReleasePackageIntegrity.h"
namespace Hollowwake {
using LaunchVerificationLog=void(*)(const std::string&);
inline HRESULT VerifySignedHollowwakePackage(LaunchVerificationLog log,bool requireCompleteReleaseProof=false){
 auto package=Windows::ApplicationModel::Package::Current;
 auto id=package->Id;
 if(std::wstring(id->Name->Data())!=L"Hollowwake.NativeClientExperiment"||std::wstring(id->Publisher->Data())!=L"CN=HollowwakeDevelopment"||std::wstring(id->FamilyName->Data())!=L"Hollowwake.NativeClientExperiment_hhk4xxjdv8gbt"||id->Architecture!=Windows::System::ProcessorArchitecture::X64)return E_ACCESSDENIED;
 auto signature=package->SignatureKind;
 if(signature!=Windows::ApplicationModel::PackageSignatureKind::Developer&&signature!=Windows::ApplicationModel::PackageSignatureKind::Enterprise&&signature!=Windows::ApplicationModel::PackageSignatureKind::Store)return E_ACCESSDENIED;
 // Refresh Package.Status on every observation; retaining its old object
 // cannot observe a deployment completing. No invalid status is accepted.
 unsigned statusFlags=0;bool healthy=false;
 for(unsigned attempt=0;attempt<=16;++attempt){
  auto state=package->Status;statusFlags=(state->DataOffline?1u:0)|(state->DependencyIssue?2u:0)|(state->DeploymentInProgress?4u:0)|(state->Disabled?8u:0)|(state->IsPartiallyStaged?16u:0)|(state->LicenseIssue?32u:0)|(state->Modified?64u:0)|(state->NeedsRemediation?128u:0)|(state->NotAvailable?256u:0)|(state->PackageOffline?512u:0)|(state->Servicing?1024u:0)|(state->Tampered?2048u:0);
  healthy=state->VerifyIsOK();if(log)log("NATIVE_DIAGNOSTIC code=902 flags="+std::to_string(statusFlags)+" HRESULT="+std::to_string(healthy?0L:static_cast<long>(HRESULT_FROM_WIN32(ERROR_INVALID_STATE)))+" total="+std::to_string(attempt));
  if(healthy||attempt==16||!(statusFlags&(4u|1024u))||(statusFlags&~(4u|16u|1024u)))break;
  std::this_thread::sleep_for(std::chrono::milliseconds(250));
 }
 if(!healthy){if(log)log("NATIVE_LOAD_BLOCKED OS package status is unusable flags="+std::to_string(statusFlags));if(log)AuditInstalledPackage(log);return HRESULT_FROM_WIN32(ERROR_INVALID_STATE);}
 if(log){
  log("NATIVE_DIAGNOSTIC code=915 flags="+std::to_string(package->IsDevelopmentMode?1u:0u)+" registered="+std::to_string(static_cast<unsigned>(signature)));
  CollectPackageMetadata(std::wstring(package->InstalledLocation->Path->Data()),log);
 }
 if(log)log("NATIVE_DIAGNOSTIC code=903");
 bool integrity=false;
 try{integrity=concurrency::create_task(package->VerifyContentIntegrityAsync()).get();}
 catch(Platform::Exception^ error){if(log)log("NATIVE_DIAGNOSTIC code=906 HRESULT="+std::to_string(static_cast<long>(error->HResult)));if(log)AuditInstalledPackage(log);return error->HResult;}
 if(log)log(std::string("NATIVE_DIAGNOSTIC code=")+(integrity?"904":"905"));
 if(!integrity||requireCompleteReleaseProof){
  const auto checked=VerifyPublishedPackageIntegrity(log);if(FAILED(checked))return checked;
  if(log)log("HOLLOWWAKE_PACKAGE_VERIFIED registered signed x64 identity and healthy OS status; authenticated release roots and every payload block verified; OS content verdict retained in diagnostic 904/905");return S_OK;
 }
 if(log)log("HOLLOWWAKE_PACKAGE_VERIFIED OS registered signed x64 package identity, status and content integrity; no unsigned/loose package accepted");
 return S_OK;
}
inline HRESULT VerifyHollowwakeAccountLaunch(const std::wstring& code,const std::wstring& account,LaunchVerificationLog log){
 if(code.size()!=43||account.size()!=32)return E_ACCESSDENIED;
 BYTE random[16];if(BCryptGenRandom(nullptr,random,sizeof(random),BCRYPT_USE_SYSTEM_PREFERRED_RNG)<0)return E_FAIL;
 const wchar_t hex[]=L"0123456789abcdef";std::wstring nonce;for(auto value:random){nonce+=hex[value>>4];nonce+=hex[value&15];}
 auto filter=ref new Windows::Web::Http::Filters::HttpBaseProtocolFilter();
 filter->AllowAutoRedirect=false;
 filter->CookieUsageBehavior=Windows::Web::Http::Filters::HttpCookieUsageBehavior::NoCookies;
 auto client=ref new Windows::Web::Http::HttpClient(filter);
 auto uri=ref new Windows::Foundation::Uri(L"https://hollowwake.jihnjohn10.chatgpt.site/client621/bootstrap/verify");
 auto request=ref new Windows::Web::Http::HttpRequestMessage(Windows::Web::Http::HttpMethod::Post,uri);
 if(!request->Headers->TryAppendWithoutValidation(L"Authorization",ref new Platform::String((L"Bearer "+code).c_str())))return E_INVALIDARG;
 auto body=ref new Windows::Data::Json::JsonObject();
 body->Insert(L"build",Windows::Data::Json::JsonValue::CreateStringValue(L"6.21-CL-4526925"));
 body->Insert(L"account_id",Windows::Data::Json::JsonValue::CreateStringValue(ref new Platform::String(account.c_str())));
 body->Insert(L"nonce",Windows::Data::Json::JsonValue::CreateStringValue(ref new Platform::String(nonce.c_str())));
 body->Insert(L"package_family",Windows::Data::Json::JsonValue::CreateStringValue(L"Hollowwake.NativeClientExperiment_hhk4xxjdv8gbt"));
 request->Content=ref new Windows::Web::Http::HttpStringContent(body->Stringify(),Windows::Storage::Streams::UnicodeEncoding::Utf8,L"application/json");
 if(log)log("HOLLOWWAKE_ACCOUNT_LAUNCH_REQUEST fixed HTTPS authority; no redirects/cookies; short-lived exchange grant only");
 auto cancellation=concurrency::cancellation_token_source();
 auto pending=client->SendRequestAsync(request,Windows::Web::Http::HttpCompletionOption::ResponseContentRead);
 Windows::Foundation::TimeSpan timeout;timeout.Duration=20LL*10000000;
 auto timer=Windows::System::Threading::ThreadPoolTimer::CreateTimer(ref new Windows::System::Threading::TimerElapsedHandler([cancellation](Windows::System::Threading::ThreadPoolTimer^) mutable {cancellation.cancel();}),timeout);
 Windows::Web::Http::HttpResponseMessage^ response=nullptr;
 try{response=concurrency::create_task(pending,cancellation.get_token()).get();}catch(...){timer->Cancel();throw;}
 timer->Cancel();
 if(response->StatusCode!=Windows::Web::Http::HttpStatusCode::Ok){if(log)log("HOLLOWWAKE_LAUNCH_DENIED live linked-account grant verification HTTP="+std::to_string((unsigned)response->StatusCode));return E_ACCESSDENIED;}
 auto text=concurrency::create_task(response->Content->ReadAsStringAsync()).get();if(text->Length()>8192)return HRESULT_FROM_WIN32(ERROR_INVALID_DATA);
 auto proof=Windows::Data::Json::JsonObject::Parse(text);
 if(proof->Size!=7||std::wstring(proof->GetNamedString(L"policy")->Data())!=L"hollowwake-launch-621-v1"||std::wstring(proof->GetNamedString(L"origin")->Data())!=L"https://hollowwake.jihnjohn10.chatgpt.site"||std::wstring(proof->GetNamedString(L"build")->Data())!=L"6.21-CL-4526925"||std::wstring(proof->GetNamedString(L"account_id")->Data())!=account||std::wstring(proof->GetNamedString(L"nonce")->Data())!=nonce||std::wstring(proof->GetNamedString(L"package_family")->Data())!=L"Hollowwake.NativeClientExperiment_hhk4xxjdv8gbt")return E_ACCESSDENIED;
 FILETIME ft;GetSystemTimeAsFileTime(&ft);ULARGE_INTEGER clock;clock.LowPart=ft.dwLowDateTime;clock.HighPart=ft.dwHighDateTime;
 const auto now=(clock.QuadPart-116444736000000000ULL)/10000;
 auto expiry=proof->GetNamedNumber(L"expires_at_ms");if(!std::isfinite(expiry)||std::floor(expiry)!=expiry||expiry<=static_cast<double>(now)||expiry>static_cast<double>(now+300000))return E_ACCESSDENIED;
 if(log)log("HOLLOWWAKE_ACCOUNT_LAUNCH_VERIFIED live unused linked-account exchange grant, matching account/build/package/nonce and bounded expiry; HTTPS verification active; game grant not consumed");
 return S_OK;
}
}
