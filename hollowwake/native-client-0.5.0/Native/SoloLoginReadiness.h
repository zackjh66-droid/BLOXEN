#pragma once
#include <string>
namespace Hollowwake { namespace Solo621 {
// Scheduling signal only. This does not authenticate a user, manufacture a
// unique ID, change game checks, or establish successful terrain/player spawn.
class LoginReadiness {
 bool loggedIn=false,frontend=false,failed=false;std::string pending;
 void Line(const std::string& line){
  if(line.find("Login failed:")!=std::string::npos||line.find("Fatal error:")!=std::string::npos){failed=true;return;}
  if(line.find("[UFortUIStateWidget_Login::EndMOTDFlow] Logged in")!=std::string::npos)loggedIn=true;
  auto state=line.find("SetUIState] states from: ");
  if(state!=std::string::npos){auto to=line.find(" to ",state);if(to!=std::string::npos){auto value=line.substr(to+4);auto end=value.find_first_of("\r\n \t");if(end!=std::string::npos)value.resize(end);frontend=value=="FrontEnd";if(value=="Login"){loggedIn=false;}}}
 }
public:
 void Feed(const char* bytes,std::size_t count){
  for(std::size_t i=0;i<count;++i){char ch=bytes[i];if(ch=='\n'){Line(pending);pending.clear();}else if(pending.size()<8192)pending.push_back(ch);else{failed=true;pending.clear();}}
 }
 bool Ready()const{return loggedIn&&frontend&&!failed;}
 bool Failed()const{return failed;}
};
} }
