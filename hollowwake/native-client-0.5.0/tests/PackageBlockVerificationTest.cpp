#include "../Native/PackageBlockVerification.h"
#include <cassert>
#include <sstream>
#ifdef _WIN32
#include <windows.h>
#include <bcrypt.h>
#else
#include <openssl/sha.h>
#endif
static bool Hash(const unsigned char* data,std::size_t bytes,Hollowwake::PackageDigest& out){
#ifdef _WIN32
 BCRYPT_ALG_HANDLE algorithm=nullptr;BCRYPT_HASH_HANDLE hash=nullptr;
 auto status=BCryptOpenAlgorithmProvider(&algorithm,BCRYPT_SHA256_ALGORITHM,nullptr,0);
 if(status>=0)status=BCryptCreateHash(algorithm,&hash,nullptr,0,nullptr,0,0);
 if(status>=0)status=BCryptHashData(hash,const_cast<PUCHAR>(data),static_cast<ULONG>(bytes),0);
 if(status>=0)status=BCryptFinishHash(hash,out.data(),static_cast<ULONG>(out.size()),0);
 if(hash)BCryptDestroyHash(hash);if(algorithm)BCryptCloseAlgorithmProvider(algorithm,0);
 return status>=0;
#else
 return SHA256(data,bytes,out.data())!=nullptr;
#endif
}
int main(){
 using namespace Hollowwake;
 std::string original(65536,'a');original+="last-block";
 std::vector<PackageDigest> hashes(2);assert(Hash(reinterpret_cast<const unsigned char*>(original.data()),65536,hashes[0]));assert(Hash(reinterpret_cast<const unsigned char*>(original.data()+65536),10,hashes[1]));
 auto check=[&](const std::string& bytes,const std::vector<PackageDigest>& expected,std::uint64_t size){std::istringstream stream(bytes);std::size_t failed=0;return VerifyPackageFile(stream,size,expected,Hash,failed);};
 assert(check(original,hashes,original.size())==PackageFileResult::Match);
 auto changed=original;changed[65536]='x';assert(check(changed,hashes,original.size())==PackageFileResult::HashMismatch);
 assert(check(original.substr(0,65536),hashes,original.size())==PackageFileResult::ReadFailure);
 assert(check(original+"x",hashes,original.size())==PackageFileResult::ExtraBytes);
 assert(check(original,{hashes[0]},original.size())==PackageFileResult::InvalidBlocks);
 std::istringstream unreadable;unreadable.setstate(std::ios::badbit);std::size_t unopenedBlock=0;assert(VerifyPackageFile(unreadable,0,{},Hash,unopenedBlock)==PackageFileResult::ReadFailure);
 assert(check("",{},0)==PackageFileResult::Match);assert(check("x",{},0)==PackageFileResult::ExtraBytes);
 std::istringstream stream(original);std::size_t failed=0;assert(VerifyPackageFile(stream,original.size(),hashes,[](const unsigned char*,std::size_t,PackageDigest&){return false;},failed)==PackageFileResult::DigestFailure);
}
