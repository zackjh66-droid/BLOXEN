#pragma once
#include <windows.h>
#include <bcrypt.h>
#include <array>
#include <string>
namespace Hollowwake {
// Fixed signing-footprint files only. Never traverses LocalState, enumerates
// arbitrary paths, or exports file contents. A digest is evidence, not trust.
struct PackageMetadataDigest {
 std::array<unsigned char,32> hash{};unsigned long long bytes=0;
 DWORD error=ERROR_SUCCESS;NTSTATUS cryptoStatus=0;
};
inline PackageMetadataDigest ReadPackageMetadataDigest(const std::wstring& path){
 PackageMetadataDigest result;
 const auto attributes=GetFileAttributesW(path.c_str());
 if(attributes==INVALID_FILE_ATTRIBUTES){result.error=GetLastError();return result;}
 if(attributes&(FILE_ATTRIBUTE_DIRECTORY|FILE_ATTRIBUTE_REPARSE_POINT)){result.error=ERROR_INVALID_DATA;return result;}
 CREATEFILE2_EXTENDED_PARAMETERS extra={};extra.dwSize=sizeof(extra);extra.dwFileAttributes=FILE_ATTRIBUTE_NORMAL;extra.dwFileFlags=FILE_FLAG_OPEN_REPARSE_POINT|FILE_FLAG_SEQUENTIAL_SCAN;
 auto file=CreateFile2(path.c_str(),GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_DELETE,OPEN_EXISTING,&extra);
 if(file==INVALID_HANDLE_VALUE){result.error=GetLastError();return result;}
 struct CloseFile{HANDLE h;~CloseFile(){CloseHandle(h);}} closeFile{file};
 LARGE_INTEGER size={};if(!GetFileSizeEx(file,&size)){result.error=GetLastError();return result;}
 if(size.QuadPart<=0||size.QuadPart>4*1024*1024){result.error=ERROR_INVALID_DATA;return result;}
 BCRYPT_ALG_HANDLE algorithm=nullptr;BCRYPT_HASH_HANDLE hash=nullptr;
 struct CloseCrypto{BCRYPT_ALG_HANDLE& algorithm;BCRYPT_HASH_HANDLE& hash;~CloseCrypto(){if(hash)BCryptDestroyHash(hash);if(algorithm)BCryptCloseAlgorithmProvider(algorithm,0);}} closeCrypto{algorithm,hash};
 auto status=BCryptOpenAlgorithmProvider(&algorithm,BCRYPT_SHA256_ALGORITHM,nullptr,0);
 if(status>=0)status=BCryptCreateHash(algorithm,&hash,nullptr,0,nullptr,0,0);
 if(status<0){result.cryptoStatus=status;return result;}
 std::array<unsigned char,16384> buffer{};auto remaining=static_cast<unsigned long long>(size.QuadPart);
 while(remaining){DWORD read=0;const DWORD wanted=remaining<buffer.size()?static_cast<DWORD>(remaining):static_cast<DWORD>(buffer.size());
  if(!ReadFile(file,buffer.data(),wanted,&read,nullptr)){result.error=GetLastError();return result;}
  if(read!=wanted){result.error=ERROR_HANDLE_EOF;return result;}
  status=BCryptHashData(hash,buffer.data(),read,0);if(status<0){result.cryptoStatus=status;return result;}remaining-=read;
 }
 DWORD extraBytes=0;if(!ReadFile(file,buffer.data(),1,&extraBytes,nullptr)){result.error=GetLastError();return result;}
 if(extraBytes){result.error=ERROR_INVALID_DATA;return result;}
 status=BCryptFinishHash(hash,result.hash.data(),static_cast<ULONG>(result.hash.size()),0);
 if(status<0){result.cryptoStatus=status;return result;}
 result.bytes=static_cast<unsigned long long>(size.QuadPart);return result;
}
template<class Read>bool MatchPackageReleaseFiles(const std::array<PackageMetadataDigest,3>& expected,Read read){
 for(unsigned i=0;i<3;++i){const auto& want=expected[i];if(!want.bytes||want.bytes>4*1024*1024||want.error||want.cryptoStatus<0)return false;
  const auto actual=read(i);if(actual.error||actual.cryptoStatus<0||actual.bytes!=want.bytes||actual.hash!=want.hash)return false;
 }return true;
}
template<class Log>void CollectPackageMetadata(const std::wstring& root,Log log){
 const wchar_t* files[]={L"AppxBlockMap.xml",L"AppxSignature.p7x",L"AppxMetadata\\CodeIntegrity.cat"};
 for(unsigned i=0;i<3;++i){
  const auto result=ReadPackageMetadataDigest(root+L"\\"+files[i]);auto message="NATIVE_PACKAGE_METADATA code="+std::to_string(i+1);
  if(result.error){log(message+" Win32="+std::to_string(result.error));continue;}
  if(result.cryptoStatus<0){log(message+" HRESULT="+std::to_string(static_cast<long>(result.cryptoStatus)));continue;}
  std::string hex;const char* alphabet="0123456789abcdef";for(auto byte:result.hash){hex+=alphabet[byte>>4];hex+=alphabet[byte&15];}
  log(message+" bytes="+std::to_string(result.bytes)+" sha256="+hex);
 }
}
}
