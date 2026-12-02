#include "../Native/PackageMetadataEvidence.h"
#include <cassert>
#include <cstring>
#include <vector>
#include <iostream>
static void Write(const std::wstring& path,const char* text){
 CREATEFILE2_EXTENDED_PARAMETERS extra={};extra.dwSize=sizeof(extra);extra.dwFileAttributes=FILE_ATTRIBUTE_NORMAL;
 auto file=CreateFile2(path.c_str(),GENERIC_WRITE,0,CREATE_ALWAYS,&extra);assert(file!=INVALID_HANDLE_VALUE);
 DWORD written=0;const auto size=static_cast<DWORD>(strlen(text));assert(WriteFile(file,text,size,&written,nullptr)&&written==size);CloseHandle(file);
}
int wmain(int argc,wchar_t** argv){
 assert(argc==2);std::wstring root(argv[1]);assert(CreateDirectoryW(root.c_str(),nullptr)||GetLastError()==ERROR_ALREADY_EXISTS);
 const auto directory=root+L"\\AppxMetadata";assert(CreateDirectoryW(directory.c_str(),nullptr)||GetLastError()==ERROR_ALREADY_EXISTS);
 const auto block=root+L"\\AppxBlockMap.xml",signature=root+L"\\AppxSignature.p7x",catalog=directory+L"\\CodeIntegrity.cat";
 Write(block,"abc");Write(signature,"abc");Write(catalog,"abc");
 std::vector<std::string> logs;Hollowwake::CollectPackageMetadata(root,[&](const std::string& line){logs.push_back(line);});assert(logs.size()==3);
 const std::string digest="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
 for(unsigned i=0;i<3;++i)assert(logs[i]=="NATIVE_PACKAGE_METADATA code="+std::to_string(i+1)+" bytes=3 sha256="+digest);
 // The bytes are actually read on each collection; no expected hash is emitted.
 std::array<Hollowwake::PackageMetadataDigest,3> expected;for(auto& e:expected)e=Hollowwake::ReadPackageMetadataDigest(block);
 auto read=[&](unsigned i){return Hollowwake::ReadPackageMetadataDigest(i==0?block:i==1?signature:catalog);};assert(Hollowwake::MatchPackageReleaseFiles(expected,read));
 const auto original=Hollowwake::ReadPackageMetadataDigest(block);Write(block,"abd");const auto changed=Hollowwake::ReadPackageMetadataDigest(block);assert(original.bytes==3&&changed.bytes==3&&original.hash!=changed.hash);assert(!Hollowwake::MatchPackageReleaseFiles(expected,read));Write(block,"abc");assert(Hollowwake::MatchPackageReleaseFiles(expected,read));auto badExpected=expected;badExpected[1].hash[0]^=1;assert(!Hollowwake::MatchPackageReleaseFiles(badExpected,read));
 Write(block,"");auto result=Hollowwake::ReadPackageMetadataDigest(block);assert(result.error==ERROR_INVALID_DATA&&result.bytes==0);
 assert(Hollowwake::ReadPackageMetadataDigest(directory).error==ERROR_INVALID_DATA);
 assert(DeleteFileW(signature.c_str()));assert(Hollowwake::ReadPackageMetadataDigest(signature).error==ERROR_FILE_NOT_FOUND);assert(!Hollowwake::MatchPackageReleaseFiles(expected,read));
 CREATEFILE2_EXTENDED_PARAMETERS extra={};extra.dwSize=sizeof(extra);extra.dwFileAttributes=FILE_ATTRIBUTE_NORMAL;
 auto file=CreateFile2(catalog.c_str(),GENERIC_READ|GENERIC_WRITE,0,OPEN_EXISTING,&extra);assert(file!=INVALID_HANDLE_VALUE);
 assert(Hollowwake::ReadPackageMetadataDigest(catalog).error==ERROR_SHARING_VIOLATION);
 LARGE_INTEGER beyond={};beyond.QuadPart=4*1024*1024+1;assert(SetFilePointerEx(file,beyond,nullptr,FILE_BEGIN)&&SetEndOfFile(file));CloseHandle(file);
 assert(Hollowwake::ReadPackageMetadataDigest(catalog).error==ERROR_INVALID_DATA);
 logs.clear();Hollowwake::CollectPackageMetadata(root,[&](const std::string& line){logs.push_back(line);});
 assert(logs.size()==3&&logs[0]=="NATIVE_PACKAGE_METADATA code=1 Win32=13"&&logs[1]=="NATIVE_PACKAGE_METADATA code=2 Win32=2"&&logs[2]=="NATIVE_PACKAGE_METADATA code=3 Win32=13");
 assert(DeleteFileW(block.c_str())&&DeleteFileW(catalog.c_str())&&RemoveDirectoryW(directory.c_str())&&RemoveDirectoryW(root.c_str()));
 std::cout<<"PASS real signing-metadata SHA256 reads, mutation, exact missing/sharing errors, empty/directory/size rejection; only fixed filenames and bounded numeric/hash evidence\n";
}
