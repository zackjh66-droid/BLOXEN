function Get-ClientFirstRunAction([string]$Text,[hashtable]$Completed){
 # Run46506376864 visibly stopped at the original Find Best Settings dialog
 # AFTER successful login/MOTD. Its Decline button occupies this client-area
 # position in the native 800x600 viewport. Keep the tested render settings.
 # Never dismiss a prelogin failure or invent a successful login/menu state.
 if(Get-ClientLoginFailure $Text){return $null}
 if(!$Completed.ContainsKey('decline-automatic-settings')-and $Text-match '\[UFortUIStateWidget_Login::EndMOTDFlow\] Logged in'-and $Text-match 'activatable panel pushed on stack for panel: ConfirmationWindow_'){
  return @{id='decline-automatic-settings';x=0.695;y=0.663}
 }
 # Actual run46512399072 reached original SubgameSelect, signed in. Its
 # Battle Royale button is at x100/y219 in the 800x600 client area. CMS was
 # unavailable, so use the observed original fallback button, not a guessed tile.
 # Never click lobby Play/matchmaking or an unidentified dialog.
 $states=[regex]::Matches($Text,'SetUIState\] states from: [A-Za-z0-9_]+ to ([A-Za-z0-9_]+)')
 if($Completed.ContainsKey('decline-automatic-settings')-and !$Completed.ContainsKey('select-battle-royale')-and $states.Count-and $states[$states.Count-1].Groups[1].Value-in @('SubgameSelect')){
  return @{id='select-battle-royale';x=0.125;y=0.365}
 }
 return $null
}
