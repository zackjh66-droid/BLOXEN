#pragma once
#include <array>
#include <cstdint>
#include <istream>
#include <vector>
namespace Hollowwake {
using PackageDigest=std::array<unsigned char,32>;
enum class PackageFileResult { Match=0, InvalidBlocks=1, ReadFailure=2, HashMismatch=3, ExtraBytes=4, DigestFailure=5 };
// AppxBlockMap hashes each uncompressed 64 KiB block independently. The last
// block hashes only its actual bytes; an empty file has zero blocks.
template<class Digest>
PackageFileResult VerifyPackageFile(std::istream& input,std::uint64_t bytes,const std::vector<PackageDigest>& hashes,Digest digest,std::size_t& failedBlock){
 failedBlock=0;
 if(!input.good())return PackageFileResult::ReadFailure;
 if(hashes.size()!=bytes/65536+(bytes%65536!=0))return PackageFileResult::InvalidBlocks;
 std::array<unsigned char,65536> block{};
 for(std::size_t i=0;i<hashes.size();++i){
  failedBlock=i;const auto count=static_cast<std::size_t>(bytes>65536?65536:bytes);
  input.read(reinterpret_cast<char*>(block.data()),static_cast<std::streamsize>(count));
  if(input.gcount()!=static_cast<std::streamsize>(count)||input.bad())return PackageFileResult::ReadFailure;
  PackageDigest actual{};if(!digest(block.data(),count,actual))return PackageFileResult::DigestFailure;
  if(actual!=hashes[i])return PackageFileResult::HashMismatch;
  bytes-=count;
 }
 char extra=0;if(input.get(extra))return PackageFileResult::ExtraBytes;
 return input.bad()?PackageFileResult::ReadFailure:PackageFileResult::Match;
}
}
