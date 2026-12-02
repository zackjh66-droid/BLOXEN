#pragma once
#include "PackageBlockVerification.h"
#include <windows.h>
#include <bcrypt.h>
#include <fstream>
#include <algorithm>
#include <set>
#include <string>
namespace Hollowwake {
inline bool IsBlockMapNode(Windows::Data::Xml::Dom::IXmlNode^ node){
 auto value=node?dynamic_cast<Platform::String^>(node->NamespaceUri):nullptr;
 return value&&std::wstring(value->Data())==L"http://schemas.microsoft.com/appx/2010/blockmap";
}
// A complete payload check. A diagnostic call without authenticated roots
// establishes no trust. Launch authorization additionally requires the exact
// block-map digest and file count from the release service over verified HTTPS.
template<class Log>
bool AuditInstalledPackage(Log log,unsigned expectedFiles=0,const PackageDigest* expectedMap=nullptr){
 try{
  const auto location=Windows::ApplicationModel::Package::Current->InstalledLocation->Path;
  const std::wstring root(location->Data());std::ifstream source(root+L"\\AppxBlockMap.xml",std::ios::binary|std::ios::ate);
  if(!source||source.tellg()<=0||source.tellg()>4*1024*1024){log("NATIVE_DIAGNOSTIC code=910 error=1");return false;}
  const auto length=static_cast<std::size_t>(source.tellg());source.seekg(0);std::string xml(length,'\0');if(!source.read(&xml[0],static_cast<std::streamsize>(length))){log("NATIVE_DIAGNOSTIC code=910 error=2");return false;}
  BCRYPT_ALG_HANDLE algorithm=nullptr;auto status=BCryptOpenAlgorithmProvider(&algorithm,BCRYPT_SHA256_ALGORITHM,nullptr,0);if(status<0){log("NATIVE_DIAGNOSTIC code=910 HRESULT="+std::to_string(static_cast<long>(status)));return false;}
  struct CloseAlgorithm{BCRYPT_ALG_HANDLE handle;~CloseAlgorithm(){BCryptCloseAlgorithmProvider(handle,0);}} close{algorithm};
  auto digest=[&](const unsigned char* data,std::size_t bytes,PackageDigest& out){BCRYPT_HASH_HANDLE hash=nullptr;auto result=BCryptCreateHash(algorithm,&hash,nullptr,0,nullptr,0,0);if(result>=0)result=BCryptHashData(hash,const_cast<PUCHAR>(data),static_cast<ULONG>(bytes),0);if(result>=0)result=BCryptFinishHash(hash,out.data(),static_cast<ULONG>(out.size()),0);if(hash)BCryptDestroyHash(hash);return result>=0;};
  if(expectedMap){PackageDigest actual{};if(!digest(reinterpret_cast<const unsigned char*>(xml.data()),xml.size(),actual)||actual!=*expectedMap){log("NATIVE_DIAGNOSTIC code=910 error=12");return false;}}
  const auto count=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,xml.data(),static_cast<int>(xml.size()),nullptr,0);if(!count){log("NATIVE_DIAGNOSTIC code=910 error=3");return false;}
  std::wstring wide(count,L'\0');if(!MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,xml.data(),static_cast<int>(xml.size()),&wide[0],count)){log("NATIVE_DIAGNOSTIC code=910 error=3");return false;}
  auto document=ref new Windows::Data::Xml::Dom::XmlDocument();auto settings=ref new Windows::Data::Xml::Dom::XmlLoadSettings();settings->ProhibitDtd=true;settings->MaxElementDepth=8;
  document->LoadXml(ref new Platform::String(wide.c_str()),settings);
  auto top=document->DocumentElement;if(!top||std::wstring(top->NodeName->Data())!=L"BlockMap"||!IsBlockMapNode(top)||std::wstring(top->GetAttribute(L"HashMethod")->Data())!=L"http://www.w3.org/2001/04/xmlenc#sha256"){log("NATIVE_DIAGNOSTIC code=910 error=4");return false;}
  auto files=top->GetElementsByTagName(L"File");if(!files->Length||files->Length>4096||(expectedFiles&&files->Length!=expectedFiles)){log("NATIVE_DIAGNOSTIC code=910 error=5");return false;}
  std::set<std::wstring> names;unsigned failures=0;
  for(unsigned i=0;i<files->Length;++i){
   auto file=dynamic_cast<Windows::Data::Xml::Dom::XmlElement^>(files->Item(i));if(!file||!IsBlockMapNode(file)){log("NATIVE_DIAGNOSTIC code=910 error=6");return false;}
   std::wstring name(file->GetAttribute(L"Name")->Data());for(auto& c:name)if(c==L'/')c=L'\\';
   if(name.empty()||name.size()>240||name[0]==L'\\'||name.find(L':')!=std::wstring::npos||name.find(L"..")!=std::wstring::npos||!names.insert(name).second){log("NATIVE_DIAGNOSTIC code=910 error=7");return false;}
   auto sizeText=file->GetAttribute(L"Size");std::wstring sizeValue(sizeText->Data());if(sizeValue.empty()||sizeValue.find_first_not_of(L"0123456789")!=std::wstring::npos){log("NATIVE_DIAGNOSTIC code=910 error=8");return false;}const auto bytes=std::stoull(sizeValue);if(bytes>1024ULL*1024*1024){log("NATIVE_DIAGNOSTIC code=910 error=8");return false;}
   auto blocks=file->GetElementsByTagName(L"Block");if(blocks->Length!=bytes/65536+(bytes%65536!=0)){log("NATIVE_DIAGNOSTIC code=910 error=9 RVA="+std::to_string(i));return false;}
   std::vector<PackageDigest> hashes;
   for(unsigned j=0;j<blocks->Length;++j){auto block=dynamic_cast<Windows::Data::Xml::Dom::XmlElement^>(blocks->Item(j));if(!block||!IsBlockMapNode(block)){log("NATIVE_DIAGNOSTIC code=910 error=10");return false;}auto value=Windows::Security::Cryptography::CryptographicBuffer::DecodeFromBase64String(block->GetAttribute(L"Hash"));Platform::Array<unsigned char>^ decoded=nullptr;Windows::Security::Cryptography::CryptographicBuffer::CopyToByteArray(value,&decoded);if(decoded->Length!=32){log("NATIVE_DIAGNOSTIC code=910 error=10");return false;}PackageDigest hash{};std::copy(decoded->Data,decoded->Data+32,hash.begin());hashes.push_back(hash);}
   const auto path=root+L"\\"+name;const auto attributes=GetFileAttributesW(path.c_str());
   if(attributes==INVALID_FILE_ATTRIBUTES||(attributes&(FILE_ATTRIBUTE_DIRECTORY|FILE_ATTRIBUTE_REPARSE_POINT))){const auto error=attributes==INVALID_FILE_ATTRIBUTES?GetLastError():ERROR_INVALID_DATA;log("NATIVE_DIAGNOSTIC code=911 RVA="+std::to_string(i)+" Win32="+std::to_string(error));++failures;continue;}
   std::ifstream input(path,std::ios::binary);std::size_t failedBlock=0;const auto result=VerifyPackageFile(input,bytes,hashes,digest,failedBlock);
   if(result!=PackageFileResult::Match){log("NATIVE_DIAGNOSTIC code=912 RVA="+std::to_string(i)+" error="+std::to_string(static_cast<unsigned>(result))+" total="+std::to_string(failedBlock));++failures;}
  }
  log("NATIVE_DIAGNOSTIC code=913 total="+std::to_string(files->Length)+" missing="+std::to_string(failures));
  return failures==0;
 }catch(Platform::Exception^ error){log("NATIVE_DIAGNOSTIC code=914 HRESULT="+std::to_string(static_cast<long>(error->HResult)));}
 catch(...){log("NATIVE_DIAGNOSTIC code=914 error=1");}
 return false;
}
}
