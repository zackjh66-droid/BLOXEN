#pragma once
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>
#include <limits>
// Original, read-only adapter for the exact 6.21 image. This is not an SDK dump.
// Every address comes from verified image references, every dereference is bounded,
// and the engine's own UFunction parameter metadata must match before any call.
namespace Hollowwake { namespace Solo621 {
using Address=std::uintptr_t;
using ReadMemory=bool(*)(void*,Address,void*,std::size_t);
using DecodeName=bool(*)(void*,Address,bool,std::string&);
struct Reader {
 void* context=nullptr;ReadMemory copy=nullptr;
 bool Bytes(Address at,void* out,std::size_t n)const{return at&&out&&n&&at<=std::numeric_limits<Address>::max()-n&&copy&&copy(context,at,out,n);}
 template<class T>bool Get(Address at,T& out)const{return Bytes(at,&out,sizeof(out));}
 bool Pointer(Address at,Address& out)const{return Get(at,out)&&out>65535&&out%8==0;}
};
struct Profile {
 static constexpr std::uint32_t ObjectReference=0x1979532,ObjectGlobal=0x5672da0;
 static constexpr std::uint32_t NamesReference=0x17a68e4,NamesGlobal=0x566e218;
 static constexpr std::uint32_t EngineReference=0x2b2546,EngineGlobal=0x57722b0;
 static constexpr std::uint32_t WorldReference=0x264a7e2,WorldGlobal=0x5774a20;
 // Derived from this image's unwind table and native-function dispatcher.
 static constexpr std::uint32_t ProcessEvent=0x194f410;
 static constexpr unsigned ProcessEventSlot=64;
 static constexpr std::uint32_t NameAnsi=0x10cb830,NameWide=0x10ccb30;
};
inline bool RipReference(const Reader& r,Address base,std::uint32_t site,std::uint8_t operation,std::uint8_t modrm,std::uint32_t target){
 std::uint8_t code[7]={};if(!r.Bytes(base+site,code,sizeof(code))||code[0]!=0x48||code[1]!=operation||code[2]!=modrm)return false;
 std::int32_t displacement=0;std::memcpy(&displacement,code+3,4);
 return static_cast<std::int64_t>(site)+7+displacement==target;
}
inline bool ValidateReferences(const Reader& r,Address base){
 return RipReference(r,base,Profile::ObjectReference,0x8d,0x0d,Profile::ObjectGlobal)
  &&RipReference(r,base,Profile::NamesReference,0x8b,0x05,Profile::NamesGlobal)
  &&RipReference(r,base,Profile::EngineReference,0x8b,0x1d,Profile::EngineGlobal)
  &&RipReference(r,base,Profile::WorldReference,0x8b,0x05,Profile::WorldGlobal);
}
inline bool ValidateNameDecoders(const Reader& r,Address base){
 // Original FNameEntry copy methods, including their original calls into the
 // running image's name decoder. Never read encoded name bytes as plain text.
 const std::uint8_t ansi[]={0x40,0x53,0x48,0x83,0xec,0x20,0x48,0x83,0xc1,0x10,0x48,0x8b,0xda,0xe8,0xce,0x6b,0xff,0xff};
 const std::uint8_t wide[]={0x40,0x53,0x48,0x83,0xec,0x20,0x48,0x83,0xc1,0x10,0x48,0x8b,0xda,0xe8,0x4e,0x59,0xff,0xff};
 std::uint8_t a[sizeof(ansi)]={},w[sizeof(wide)]={};return r.Bytes(base+Profile::NameAnsi,a,sizeof(a))&&!std::memcmp(a,ansi,sizeof(a))&&r.Bytes(base+Profile::NameWide,w,sizeof(w))&&!std::memcmp(w,wide,sizeof(w));
}
class Reflection {
 Reader memory;Address base,names=0,chunks=0;std::int32_t objectCount=0,nameCount=0;DecodeName decode;
public:
 Reflection(Reader reader,Address image,DecodeName decoder):memory(reader),base(image),decode(decoder){}
 bool Initialize(std::string& why){
  if(!ValidateReferences(memory,base)){why="exact image RIP references differ";return false;}
  Address objects=base+Profile::ObjectGlobal+0x108;std::int32_t chunkCount=0,maxObjects=0;
  if(!memory.Pointer(base+Profile::NamesGlobal,names)||!memory.Get(names+0x610,nameCount)||nameCount<1||nameCount>2097152){why="name table not initialized or exceeds bound";return false;}
  if(!memory.Pointer(objects,chunks)||!memory.Get(objects+0x14,objectCount)||!memory.Get(objects+0x10,maxObjects)||!memory.Get(objects+0x1c,chunkCount)||objectCount<1||objectCount>2097152||maxObjects<objectCount||maxObjects>2162688||chunkCount<1||chunkCount>33||objectCount>chunkCount*65536){why="object array not initialized or layout differs";return false;}
  std::string zero;if(!Name(0,zero)||zero!="None"){why="name zero is not None";return false;}return true;
 }
 bool Name(std::int32_t index,std::string& out)const{
  out.clear();if(index<0||index>=nameCount)return false;Address chunk=0,entry=0;std::uint32_t header=0;
  if(!memory.Pointer(names+0x70+8*static_cast<Address>(index/16384),chunk)||!memory.Pointer(chunk+8*static_cast<Address>(index%16384),entry)||!memory.Get(entry,header)||static_cast<std::int32_t>(header>>1)!=index)return false;
  if(!decode||!decode(memory.context,entry,(header&1)!=0,out)||out.size()>=1024)return false;
  for(unsigned char ch:out)if(ch<32||ch>126)return false;
  return true;
 }
 bool ObjectName(Address object,std::string& out)const{std::int32_t index=-1;return memory.Get(object+0x18,index)&&Name(index,out);}
 bool ClassName(Address object,const char* expected)const{Address cls=0;std::string name;return memory.Pointer(object+0x10,cls)&&ObjectName(cls,name)&&name==expected;}
 bool PackageOwner(Address object,const char* owner)const{Address outer=0;std::string name;return memory.Pointer(object+0x20,outer)&&ObjectName(outer,name)&&name==owner;}
 bool At(std::int32_t index,Address& out)const{
  out=0;if(index<0||index>=objectCount)return false;Address chunk=0;std::int32_t internal=-1;
  return memory.Pointer(chunks+8*static_cast<Address>(index/65536),chunk)&&memory.Pointer(chunk+24*static_cast<Address>(index%65536),out)&&memory.Get(out+0xc,internal)&&internal==index;
 }
 bool FindConsoleObjects(Address& cdo,Address& function,std::string& why)const{
  cdo=0;function=0;unsigned cdos=0,functions=0;
  for(std::int32_t i=0;i<objectCount;++i){Address object=0;if(!At(i,object))continue;std::string name;if(!ObjectName(object,name))continue;
   if(name=="Default__KismetSystemLibrary"&&ClassName(object,"KismetSystemLibrary")&&PackageOwner(object,"/Script/Engine")){cdo=object;++cdos;}
   if(name=="ExecuteConsoleCommand"&&ClassName(object,"Function")){
    Address outer=0;if(memory.Pointer(object+0x20,outer)&&ObjectName(outer,name)&&name=="KismetSystemLibrary"&&PackageOwner(outer,"/Script/Engine")){function=object;++functions;}
   }
  }
  if(cdos!=1||functions!=1){why="expected exactly one Engine Kismet CDO and ExecuteConsoleCommand UFunction";return false;}return true;
 }
 bool ConsoleParameters(Address function,std::string& why)const{
  std::uint32_t flags=0;if(!memory.Get(function+0x88,flags)||(flags&0x2400)!=0x2400){why="console function is not native and static";return false;}
  unsigned layouts=0;for(Address num:{Address(0x8c),Address(0x8e)}){std::uint8_t count=0;std::uint16_t size=0,ret=0;if(memory.Get(function+num,count)&&memory.Get(function+num+2,size)&&memory.Get(function+num+4,ret)&&count==3&&size==32&&ret==0xffff)++layouts;}
  if(layouts!=1){why="console parameter header differs from three arguments / 32 bytes / void";return false;}
  struct Parameter{std::string name;Address property;std::int32_t size;};std::vector<Parameter> parameters;std::vector<Address> visited;Address field=0;
  if(!memory.Pointer(function+0x38,field)){why="console parameter children absent";return false;}
  while(field){if(visited.size()>=32){why="parameter graph exceeds bound";return false;}for(auto old:visited)if(old==field){why="parameter graph contains cycle";return false;}visited.push_back(field);
   std::uint64_t propertyFlags=0;std::int32_t size=0;std::string name;if(!memory.Get(field+0x38,propertyFlags)||!memory.Get(field+0x34,size)||!ObjectName(field,name)){why="parameter property unreadable";return false;}
   if(propertyFlags&0x80)parameters.push_back({name,field,size});
   if(!memory.Get(field+0x28,field)){why="parameter link unreadable";return false;}
  }
  if(parameters.size()!=3){why="console reflected parameter count differs";return false;}
  unsigned propertyLayouts=0;for(Address offset:{Address(0x44),Address(0x50)}){
   unsigned matched=0;for(const auto& p:parameters){std::int32_t at=-1;if(!memory.Get(p.property+offset,at))continue;
    if(p.name=="WorldContextObject"&&at==0&&p.size==8)matched|=1;
    if(p.name=="Command"&&at==8&&p.size==16)matched|=2;
    if(p.name=="SpecificPlayer"&&at==24&&p.size==8)matched|=4;
   }if(matched==7)++propertyLayouts;
  }
  if(propertyLayouts!=1){why="console property names, offsets or sizes differ";return false;}return true;
 }
 bool FrontendWorld(Address& world,std::string& why)const{
  std::string name;if(!memory.Pointer(base+Profile::WorldGlobal,world)||!ClassName(world,"World")||!ObjectName(world,name)||name!="Frontend"){why="current world is not original Frontend";return false;}return true;
 }
 bool ProcessEvent(Address cdo,Address imageBytes,Address& result,std::string& why)const{
  result=0;Address table=0;if(!memory.Pointer(cdo,table)){why="Kismet vtable unreadable";return false;}
  const std::uint8_t prefix[]={0x40,0x55,0x56,0x57,0x41,0x54,0x41,0x55,0x41,0x56,0x41,0x57,0x48,0x81,0xec,0xf0,0,0,0,0x48,0x8d,0x6c,0x24,0x30};
  const std::uint8_t flagTest[]={0xf7,0x86,0x88,0,0,0,0,4,0,0};
  if(imageBytes<Profile::ProcessEvent+0x92){why="original ProcessEvent exceeds image";return false;}
  Address expected=base+Profile::ProcessEvent;std::uint8_t bytes[sizeof(prefix)]={},flags[sizeof(flagTest)]={};
  if(!memory.Bytes(expected,bytes,sizeof(bytes))||std::memcmp(bytes,prefix,sizeof(prefix))||!memory.Bytes(expected+0x88,flags,sizeof(flags))||std::memcmp(flags,flagTest,sizeof(flags))){why="original ProcessEvent code differs from exact 6.21 dispatcher";return false;}
  // This exact ABI places ProcessEvent before GetFunctionCallspace(+0x208)
  // and CallRemoteFunction(+0x210). Do not scan beyond the proven prefix into
  // an adjacent class's vtable and misclassify it as a duplicate method.
  Address selected=0;if(!memory.Get(table+Profile::ProcessEventSlot*8,selected)||selected!=expected){why="exact ProcessEvent vtable slot differs";return false;}
  unsigned matches=0;for(unsigned i=0;i<=Profile::ProcessEventSlot;++i){Address fn=0;if(!memory.Get(table+i*8,fn)){why="Kismet vtable prefix incomplete";return false;}if(fn==expected)++matches;}
  if(matches!=1){why="original ProcessEvent is absent or ambiguous in Kismet vtable";return false;}result=expected;return true;
 }
};
struct StringArgument {const wchar_t* data;std::int32_t count,capacity;};
struct ConsoleArguments {void* world;StringArgument command;void* player;};
static_assert(sizeof(StringArgument)==16&&sizeof(ConsoleArguments)==32,"Original 6.21 console parameter ABI");
} }
