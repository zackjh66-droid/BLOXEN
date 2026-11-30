#include "../Native/ClientServiceConfig.h"
#include <cassert>
#include <iostream>
int main(){
 const std::string input="\xef\xbb\xbf; preserve comment\r\n[Renderer]\r\nQuality=3\r\n[OnlineSubsystemMcp.AccountServiceMcp Prod]\r\nProtocol=http\r\nDomain=account-public-service-prod03.ol.epicgames.com\r\n+AltDomains=account-public-service-prod.ak.epicgames.com\r\n!AltDomains=old\r\nClientId=owned-client\r\n[Unrelated]\r\nDomain=unrelated.example\r\n";
 auto merged=Hollowwake::MergeClientServiceConfig(input);
 assert(merged.find("epicgames.com")==std::string::npos);
 assert(merged.find("ClientId=owned-client\r\n")!=std::string::npos);
 assert(merged.find("[Renderer]\r\nQuality=3\r\n")!=std::string::npos);
 assert(merged.find("Domain=unrelated.example\r\n")!=std::string::npos);
 assert(merged.find("Protocol=http\r")==std::string::npos);
 for(auto service:{"BaseServiceMcp","AccountServiceMcp","GameServiceMcp"})for(auto suffix:{""," Fortnite"," Prod"," Fortnite Prod"}){
  std::string header="[OnlineSubsystemMcp."+std::string(service)+suffix+"]\nProtocol=https\nDomain=hollowwake.jihnjohn10.chatgpt.site\n!AltDomains=ClearArray\nAltDomains=hollowwake.jihnjohn10.chatgpt.site\n";
  assert(merged.find(header)!=std::string::npos);
 }
 auto twice=Hollowwake::MergeClientServiceConfig(merged);
 assert(twice==merged);
 assert(twice.find("epicgames.com")==std::string::npos);
 // Repeat launches must have precisely one primary/alternate value per scope.
 size_t at=0,count=0;while((at=twice.find("\nDomain=hollowwake.",at))!=std::string::npos){++count;++at;}assert(count==64);
 // Regression: service-specific overrides outrank the base service, including
 // its alternate domains. Retain unrelated service fields and disabled features.
 const auto startup=Hollowwake::MergeClientServiceConfig(
  "[OnlineSubsystemMcp.OnlineFriendsMcp Fortnite Prod]\nDomain=friends-public-service-prod06.ol.epicgames.com\n+AltDomains=friends-public-service-prod.ak.epicgames.com\nRequestTimeout=17\n"
  "[OnlineSubsystemMcp.OnlineServiceAvailabilityMcp Prod]\nDomain=lightswitch-public-service-prod06.ol.epicgames.com\n"
  "[OnlineSubsystemMcp.OnlineUserCloudMcp]\nDomain=old-cloud.example\n"
  "[OnlineSubsystemMcp.XMPP]\nDomain=unimplemented-xmpp.example\nEnabled=false\n");
 assert(startup.find("epicgames.com")==std::string::npos);
 assert(startup.find("old-cloud.example")==std::string::npos);
 assert(startup.find("RequestTimeout=17")!=std::string::npos);
 assert(startup.find("Domain=unimplemented-xmpp.example\nEnabled=false")!=std::string::npos);
 for(const auto& name:{"OnlineFriendsMcp Fortnite Prod","OnlineServiceAvailabilityMcp Prod","OnlineUserCloudMcp"})
  assert(startup.find("[OnlineSubsystemMcp."+std::string(name)+"]\nProtocol=https\nDomain=hollowwake.jihnjohn10.chatgpt.site")!=std::string::npos);
 assert(Hollowwake::MergeClientServiceConfig(startup)==startup);
 auto mixed=Hollowwake::MergeClientServiceConfig("[onlinesubsystemmcp.accountservicemcp prod]\n DoMaIn = old.example\n .AltDomains = old.example\n-AltDomains=old2.example\n");assert(mixed.find("old.example")==std::string::npos);assert(mixed.find("old2.example")==std::string::npos);
 for(const auto& bad:{std::string(1024*1024+1,'x'),std::string("a\0b",3)}){bool rejected=false;try{Hollowwake::MergeClientServiceConfig(bad);}catch(const std::invalid_argument&){rejected=true;}assert(rejected);}
 assert(merged.find("bAllowLauncherCheck=True")!=std::string::npos);
 auto verified=Hollowwake::MergeClientServiceConfig(merged,true);
 assert(verified.find("bAllowLauncherCheck=False")!=std::string::npos);
 assert(verified.find("bAllowPakCheck=True")!=std::string::npos&&verified.find("bCloseOnPakCheck=True")!=std::string::npos);
 assert(Hollowwake::MergeClientServiceConfig(verified,true)==verified);
 auto rearmed=Hollowwake::MergeClientServiceConfig(verified,false);assert(rearmed==merged);
 auto hostile=Hollowwake::MergeClientServiceConfig("[uac-fe]\n bAllowLauncherCheck=False\n+bAllowPakCheck=False\nbCloseOnPakCheck=False\nUnrelated=retained\n",false);
 assert(hostile.find("=False")==std::string::npos);assert(hostile.find("Unrelated=retained")!=std::string::npos);
 std::cout<<"PASS production MCP config merge: primary/alternate routes, section passes, unrelated settings, repeat launch and invalid input; game consumption/login untested\n";
}
