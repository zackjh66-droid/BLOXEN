#pragma once
#include <string>
#include <vector>
#include <stdexcept>
namespace Hollowwake {
// Exact 6.21 MCP reader (RVA 0x624400): Protocol, Domain and AltDomains.
// Section passes at 0x623ce0 append a SPACE and AppName/BackendEnvironment.
// This is configuration, not an authentication-success or TLS bypass.
inline std::string MergeClientServiceConfig(const std::string& existing,bool hollowwakeLaunchVerified=false) {
 if(existing.size()>1024*1024||existing.find('\0')!=std::string::npos)
  throw std::invalid_argument("Client Engine.ini must be bounded UTF-8 text");
 const std::string target="hollowwake.jihnjohn10.chatgpt.site";
 // The per-service sections override BaseServiceMcp. Original run46486662419
 // proved the friends override still selected the vendor hosts. These exact
 // HTTP service names also occur in the 6.21 image's startup constructors.
 // Leave commerce, matchmaking, XMPP and STOMP configuration untouched: HTTP
 // domain routing does not implement those protocols or enable their features.
 const std::vector<std::string> services={
  "OnlineSubsystemMcp.BaseServiceMcp","OnlineSubsystemMcp.AccountServiceMcp","OnlineSubsystemMcp.GameServiceMcp",
  "OnlineSubsystemMcp.OnlineFriendsMcp","OnlineSubsystemMcp.OnlineServiceAvailabilityMcp",
  "OnlineSubsystemMcp.OnlineGameAccessMcp","OnlineSubsystemMcp.OnlineEulaServiceMcp",
  "OnlineSubsystemMcp.OnlineEntitlementsMcp","OnlineSubsystemMcp.OnlineUserCloudMcp",
  "OnlineSubsystemMcp.OnlineTitleFileMcp","OnlineSubsystemMcp.OnlineUsersMcp",
  "OnlineSubsystemMcp.OnlineAccountMappingMcp","OnlineSubsystemMcp.OnlineBuildInfoMcpV2",
  "OnlineSubsystemMcp.OnlineIdentityMcp","OnlineSubsystemMcp.OnlineConnectionStatusMcp",
  "OnlineSubsystemMcp.OnlineWaitingRoomMcp"
 };
 const std::vector<std::string> suffixes={""," Fortnite"," Prod"," Fortnite Prod"};
 std::vector<std::string> sections;
 for(const auto& service:services)for(const auto& suffix:suffixes)sections.push_back(service+suffix);
 std::string managed;
 for(const auto& name:sections)managed+="["+name+"]\nProtocol=https\nDomain="+target+"\n!AltDomains=ClearArray\nAltDomains="+target+"\n";
 // Original 6.21 reads [UAC-FE] from GEngineIni (global RVA0x556c890).
 // The caller may replace ONLY the vendor launcher requirement after actual
 // signed-package integrity and live linked-account grant verification.
 // PAK validation remains enabled and a PAK failure remains fatal.
 const auto policy=[](bool verified){return std::string("[UAC-FE]\nbAllowLauncherCheck=")+(verified?"False":"True")+"\nbAllowPakCheck=True\nbCloseOnPakCheck=True\n";};
 auto source=existing;
 for(const auto& old:{managed+policy(false),managed+policy(true),managed})
  if(source.size()>=old.size()&&source.compare(source.size()-old.size(),old.size(),old)==0){source.resize(source.size()-old.size());break;}
 managed+=policy(hollowwakeLaunchVerified);
 auto trim=[](std::string s){auto a=s.find_first_not_of(" \t\r");if(a==std::string::npos)return std::string();return s.substr(a,s.find_last_not_of(" \t\r")-a+1);};
 auto lower=[](std::string s){for(auto& c:s)if(c>='A'&&c<='Z')c+=32;return s;};
 std::string result,section;
 size_t begin=(source.compare(0,3,"\xef\xbb\xbf")==0?3:0);
 while(begin<source.size()) {
  auto end=source.find('\n',begin);if(end==std::string::npos)end=source.size();
  auto line=source.substr(begin,end-begin),clean=trim(line);bool owned=false;
  if(clean.size()>=2&&clean.front()=='['&&clean.back()==']')section=lower(trim(clean.substr(1,clean.size()-2)));
  for(const auto& candidate:sections)if(section==lower(candidate)){owned=true;break;}
  bool replace=false;
  const bool launcher=section=="uac-fe";
  if((owned||launcher)&&!clean.empty()&&clean.front()!=';'&&clean.front()!='#') {
   auto equals=clean.find('=');if(equals!=std::string::npos) {
    auto key=trim(clean.substr(0,equals));if(!key.empty()&&std::string("+-.!").find(key.front())!=std::string::npos)key=trim(key.substr(1));
    key=lower(key);replace=owned?(key=="protocol"||key=="domain"||key=="altdomains"):(key=="ballowlaunchercheck"||key=="ballowpakcheck"||key=="bcloseonpakcheck");
   }
  }
  if(!replace){result+=line;if(end<source.size())result+='\n';}
  begin=end+1;
 }
 if(!result.empty()&&result.back()!='\n')result+='\n';
 // Repeated section headers merge in UE config. Old managed values above are
 // removed, including all array operators, while other settings remain intact.
 result+=managed;
 if(result.size()>1024*1024)throw std::invalid_argument("Merged client Engine.ini exceeds bound");
 return result;
}
}
