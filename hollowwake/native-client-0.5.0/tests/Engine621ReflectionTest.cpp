#include "../Native/Engine621Reflection.h"
#include "../Native/SoloLoginReadiness.h"
#include <map>
#include <iostream>
#include <stdexcept>
using namespace Hollowwake::Solo621;
static void Require(bool value,const char* message){if(!value)throw std::runtime_error(message);}
struct Fixture {
 std::map<Address,std::vector<unsigned char>> regions;
 static constexpr Address base=0x100000000,root=0x200000000,namesChunk=root+0x1000,objectsChunk=root+0x3000,objectTable=root+0x4000,vtable=root+0x5000;
 Reader reader{this,Copy};
 unsigned nameCopies=0;
 static bool NameCopy(void* context,Address entry,bool wide,std::string& out){
  auto& f=*static_cast<Fixture*>(context);++f.nameCopies;out.clear();
  for(unsigned i=0;i<1024;++i){std::uint16_t ch=0;if(wide){if(!f.reader.Get(entry+0x10+i*2,ch))return false;}else{unsigned char byte=0;if(!f.reader.Get(entry+0x10+i,byte))return false;ch=byte;}if(!ch)return true;if(ch>127)return false;out.push_back(static_cast<char>(ch));}return false;
 }
 static bool RefuseName(void*,Address,bool,std::string&){return false;}
 static bool Copy(void* context,Address address,void* out,std::size_t n){auto& regions=static_cast<Fixture*>(context)->regions;auto it=regions.upper_bound(address);if(it==regions.begin())return false;--it;auto delta=address-it->first;if(delta>it->second.size()||n>it->second.size()-delta)return false;std::memcpy(out,it->second.data()+delta,n);return true;}
 void Region(Address at,std::size_t size){regions[at].resize(size);}
 template<class T>void Put(Address at,T value){auto it=regions.upper_bound(at);Require(it!=regions.begin(),"fixture region absent");--it;auto delta=at-it->first;Require(delta<=it->second.size()&&sizeof(value)<=it->second.size()-delta,"fixture write overflow");std::memcpy(it->second.data()+delta,&value,sizeof(value));}
 Address Object(unsigned i)const{return root+0x10000+i*0x200;}
 void Reference(unsigned site,unsigned target,unsigned char op,unsigned char mod){Region(base+site,7);Put<unsigned char>(base+site,0x48);Put<unsigned char>(base+site+1,op);Put<unsigned char>(base+site+2,mod);Put<std::int32_t>(base+site+3,static_cast<std::int32_t>(target-site-7));}
 Fixture(){
  Reference(Profile::ObjectReference,Profile::ObjectGlobal,0x8d,0x0d);Reference(Profile::NamesReference,Profile::NamesGlobal,0x8b,0x05);Reference(Profile::EngineReference,Profile::EngineGlobal,0x8b,0x1d);Reference(Profile::WorldReference,Profile::WorldGlobal,0x8b,0x05);
  Region(base+Profile::NamesGlobal,8);Put<Address>(base+Profile::NamesGlobal,root);Region(root,0x618);Region(namesChunk,1024);Put<Address>(root+0x70,namesChunk);
  const char* names[]={"None","Default__KismetSystemLibrary","KismetSystemLibrary","/Script/Engine","ExecuteConsoleCommand","Function","Frontend","World","WorldContextObject","Command","SpecificPlayer"};
  Put<std::int32_t>(root+0x610,11);
  for(unsigned i=0;i<11;++i){Address entry=root+0x6000+i*0x100;Region(entry,0x100);Put<Address>(namesChunk+i*8,entry);Put<std::uint32_t>(entry,i*2);for(unsigned j=0;j<std::strlen(names[i]);++j)Put<char>(entry+0x10+j,names[i][j]);}
  Region(base+Profile::ObjectGlobal,0x140);Address array=base+Profile::ObjectGlobal+0x108;
  Put<Address>(array,objectTable);Put<std::int32_t>(array+0x10,2162688);Put<std::int32_t>(array+0x14,10);Put<std::int32_t>(array+0x1c,33);
  Region(objectTable,33*8);Put<Address>(objectTable,objectsChunk);Region(objectsChunk,10*24);Region(vtable,128*8);
  for(unsigned i=0;i<10;++i){auto obj=Object(i);Region(obj,0x180);Put<std::int32_t>(obj+0xc,i);Put<Address>(objectsChunk+i*24,obj);Put<Address>(obj,vtable);}
  for(unsigned i=0;i<128;++i)Put<Address>(vtable+i*8,base+0x1000);
  Put<Address>(vtable+64*8,base+Profile::ProcessEvent);Region(base+Profile::ProcessEvent,0x100);
  const unsigned char prefix[]={0x40,0x55,0x56,0x57,0x41,0x54,0x41,0x55,0x41,0x56,0x41,0x57,0x48,0x81,0xec,0xf0,0,0,0,0x48,0x8d,0x6c,0x24,0x30};for(unsigned i=0;i<sizeof(prefix);++i)Put<unsigned char>(base+Profile::ProcessEvent+i,prefix[i]);
  const unsigned char flag[]={0xf7,0x86,0x88,0,0,0,0,4,0,0};for(unsigned i=0;i<sizeof(flag);++i)Put<unsigned char>(base+Profile::ProcessEvent+0x88+i,flag[i]);
  const int nameIndex[]={1,2,3,4,5,6,7,8,9,10};for(unsigned i=0;i<10;++i)Put<std::int32_t>(Object(i)+0x18,nameIndex[i]);
  Put<Address>(Object(0)+0x10,Object(1));Put<Address>(Object(0)+0x20,Object(2));Put<Address>(Object(1)+0x20,Object(2));
  Put<Address>(Object(3)+0x10,Object(4));Put<Address>(Object(3)+0x20,Object(1));Put<std::uint32_t>(Object(3)+0x88,0x2400);Put<std::uint8_t>(Object(3)+0x8c,3);Put<std::uint16_t>(Object(3)+0x8e,32);Put<std::uint16_t>(Object(3)+0x90,0xffff);Put<Address>(Object(3)+0x38,Object(7));
  Put<Address>(Object(5)+0x10,Object(6));Region(base+Profile::WorldGlobal,8);Put<Address>(base+Profile::WorldGlobal,Object(5));
  const int size[]={8,16,8},offset[]={0,8,24};for(unsigned i=0;i<3;++i){auto prop=Object(7+i);Put<std::uint64_t>(prop+0x38,0x80);Put<int>(prop+0x34,size[i]);Put<int>(prop+0x44,offset[i]);Put<int>(prop+0x50,-1);Put<Address>(prop+0x28,i==2?0:Object(8+i));}
 }
};
int main(){try{
 std::string why;Fixture f;Reflection reflection(f.reader,Fixture::base,Fixture::NameCopy);Require(reflection.Initialize(why),why.c_str());Address cdo=0,fn=0,world=0,event=0;
 Require(reflection.FindConsoleObjects(cdo,fn,why),why.c_str());Require(cdo==f.Object(0)&&fn==f.Object(3),"wrong actual objects");Require(reflection.ConsoleParameters(fn,why),why.c_str());Require(reflection.FrontendWorld(world,why),why.c_str());Require(reflection.ProcessEvent(cdo,0x6317000,event,why),why.c_str());Require(event==Fixture::base+Profile::ProcessEvent,"wrong event");
 Reflection withCopy(f.reader,Fixture::base,Fixture::NameCopy);Require(withCopy.Initialize(why)&&withCopy.FindConsoleObjects(cdo,fn,why)&&f.nameCopies>0,"name-copy API callback not used");
 Reflection refusingCopy(f.reader,Fixture::base,Fixture::RefuseName);Require(!refusingCopy.Initialize(why),"failed original name copy incorrectly fell back to encoded bytes");
 f.Put<int>(f.Object(8)+0x44,9);Require(!reflection.ConsoleParameters(fn,why),"bad parameter offset accepted");f.Put<int>(f.Object(8)+0x44,8);
 f.Put<Address>(f.Object(9)+0x28,f.Object(7));Require(!reflection.ConsoleParameters(fn,why),"cyclic properties accepted");f.Put<Address>(f.Object(9)+0x28,0);
 f.Put<unsigned>(fn+0x88,0);Require(!reflection.ConsoleParameters(fn,why),"non-native function accepted");f.Put<unsigned>(fn+0x88,0x2400);
 f.Put<unsigned char>(fn+0x8c,4);Require(!reflection.ConsoleParameters(fn,why),"wrong parameter count accepted");f.Put<unsigned char>(fn+0x8c,3);
 f.Put<Address>(Fixture::vtable+63*8,event);Require(!reflection.ProcessEvent(cdo,0x6317000,event,why),"ambiguous vtable accepted");f.Put<Address>(Fixture::vtable+63*8,Fixture::base+0x1000);
 f.Put<Address>(Fixture::vtable+100*8,Fixture::base+Profile::ProcessEvent);Require(reflection.ProcessEvent(cdo,0x6317000,event,why),"adjacent class vtable wrongly treated as this class");
 f.Put<int>(f.Object(5)+0x18,0);Require(!reflection.FrontendWorld(world,why),"non-frontend accepted");f.Put<int>(f.Object(5)+0x18,6);
 f.Put<unsigned char>(Fixture::base+Profile::ObjectReference,0x49);Require(!reflection.Initialize(why),"different image accepted");
 char value=0;Require(!f.reader.Bytes(~Address(0)-1,&value,3)&&!f.reader.Bytes(0,&value,1)&&!f.reader.Bytes(Fixture::base,nullptr,1),"invalid reads accepted");
 const std::string login="[UFortUIStateWidget_Login::EndMOTDFlow] Logged in\n",front="[UFortUIManagerWidget_NUI::SetUIState] states from: SubgameSelect to FrontEnd\n",back="[UFortUIManagerWidget_NUI::SetUIState] states from: FrontEnd to Login\n";
 LoginReadiness ready;ready.Feed(front.data(),front.size());Require(!ready.Ready(),"UI alone authenticated");ready.Feed(login.data(),login.size()-1);Require(!ready.Ready(),"partial line accepted");ready.Feed("\n",1);Require(ready.Ready(),"fresh login not scheduled");ready.Feed(back.data(),back.size());Require(!ready.Ready(),"logout ignored");ready.Feed(front.data(),front.size());Require(!ready.Ready(),"old login reused");ready.Feed(login.data(),login.size());Require(ready.Ready(),"new login ignored");std::string failure="Login failed: client_missing_unique_id\n";ready.Feed(failure.data(),failure.size());Require(!ready.Ready()&&ready.Failed(),"real login failure ignored");
 std::cout<<"PASS exact-image reflection bounds, real-parameter validation, vtable ambiguity, and fresh-login scheduling fixtures; no Fortnite execution claimed\n";return 0;
 }catch(const std::exception& e){std::cerr<<e.what()<<"\n";return 1;}}
