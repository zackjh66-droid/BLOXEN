function Get-ClientFirstRunAction([string]$Text,[hashtable]$Completed){
 # Run46506376864 visibly stopped at the original Find Best Settings dialog
 # AFTER successful login/MOTD. Its Decline button occupies this client-area
 # position in the native 800x600 viewport. Keep the tested render settings.
 # Never dismiss a prelogin failure or invent a successful login/menu state.
 if(Get-ClientLoginFailure $Text){return $null}
 if(!$Completed.ContainsKey('decline-automatic-settings')-and $Text-match '\[UFortUIStateWidget_Login::EndMOTDFlow\] Logged in'-and $Text-match 'activatable panel pushed on stack for panel: ConfirmationWindow_'){
  return @{id='decline-automatic-settings';x=0.695;y=0.663}
 }
 # 6.21's original two-mode screen places Battle Royale on the right. Only
 # select it after the original UI reports that mode-selection state. Never
 # click Play/matchmaking, a purchase, or an unidentified dialog.
 $states=[regex]::Matches($Text,'SetUIState\] states from: [A-Za-z0-9_]+ to ([A-Za-z0-9_]+)')
 if($Completed.ContainsKey('decline-automatic-settings')-and !$Completed.ContainsKey('select-battle-royale')-and $states.Count-and $states[$states.Count-1].Groups[1].Value-in @('GameModeSelect','SelectGameMode')){
  return @{id='select-battle-royale';x=0.75;y=0.5}
 }
 return $null
}
