# Uses a fresh normal account and the same public device/game APIs as users.
# Secret responses stay in memory; output contains only counts and template IDs.
function Test-FreeShopClaims621($Origin,$Browser){
 $deviceToken=$null;$gameToken=$null
 function DevicePost($path,$body){Invoke-RestMethod -Method Post -Uri ($Origin+$path) -ContentType 'application/json' -Body ($body|ConvertTo-Json -Compress) -TimeoutSec 30}
 function GameCall($path,$body=$null){
  $args=@{Uri=$Origin+$path;Headers=@{Authorization='Bearer '+$gameToken};TimeoutSec=30}
  if($null-ne $body){$args.Method='POST';$args.ContentType='application/json';$args.Body=$body|ConvertTo-Json -Compress -Depth 5};Invoke-RestMethod @args
 }
 try{
  $code=DevicePost '/api/device/code' @{client_id='hollowwake-uwp'}
  foreach($path in @('/api/link/verify','/api/link/approve')){$null=Invoke-RestMethod -Method Post -Uri ($Origin+$path) -WebSession $Browser -Headers @{Origin=$Origin} -ContentType 'application/json' -Body (@{user_code=$code.user_code}|ConvertTo-Json -Compress) -TimeoutSec 30}
  Start-Sleep -Seconds ([Math]::Max(6,[int]$code.interval))
  $linked=DevicePost '/api/device/token' @{client_id='hollowwake-uwp';device_code=$code.device_code;grant_type='urn:ietf:params:oauth:grant-type:device_code'};$code=$null;$deviceToken=$linked.access_token;$linked=$null
  if(!$deviceToken){throw 'Normal own-account test device did not redeem'}
  $grant=Invoke-RestMethod -Method Post -Uri ($Origin+'/api/client-adapter/exchange') -Headers @{Authorization='Bearer '+$deviceToken} -ContentType 'application/json' -Body '{}' -TimeoutSec 30
  $game=Invoke-RestMethod -Method Post -Uri ($Origin+'/account/api/oauth/token') -ContentType 'application/x-www-form-urlencoded' -Body @{grant_type='exchange_code';exchange_code=$grant.exchange_code;client_id='hollowwake-fortnite-621'} -TimeoutSec 30
  $grant=$null;$gameToken=$game.access_token;$account=$game.account_id;$game=$null
  $catalog=GameCall '/fortnite/api/storefront/v2/catalog'
  $free=@($catalog.storefronts|ForEach-Object{$_.catalogEntries}|Where-Object{$_.prices[0].finalPrice-eq 0})
  if($free.Count-lt 1){throw 'Live verified free shop has no active offers'}
  $claimed=@()
  foreach($offer in $free){
   $claim=GameCall ('/fortnite/api/game/v2/profile/'+$account+'/client/PurchaseCatalogEntry?profileId=common_core&rvn=-1') @{offerId=$offer.offerId;purchaseQuantity=1;currency='MtxCurrency';currencySubType='';expectedTotalPrice=0}
   if(!$claim.multiUpdate-or $claim.multiUpdate[0].profileId-ne 'athena'){throw 'Free claim omitted real Athena update'}
   $claimed+=@($offer.itemGrants|ForEach-Object{$_.templateId})
  }
  $path='/fortnite/api/game/v2/profile/'+$account+'/client/'
  $profile=GameCall ($path+'QueryProfile?profileId=athena&rvn=-1') @{}
  $items=$profile.profileChanges[0].profile.items
  foreach($template in $claimed){if(!@($items.PSObject.Properties|Where-Object{$_.Value.templateId-eq $template}).Count){throw 'Claim did not persist into original Athena profile'}}
  $character=$items.PSObject.Properties|Where-Object{$_.Value.templateId-like 'AthenaCharacter:*'}|Select-Object -First 1
  if($character){$equipped=GameCall ($path+'EquipBattleRoyaleCustomization?profileId=athena&rvn='+$profile.profileRevision) @{slotName='Character';itemToSlot=$character.Name;variantUpdates=@()};if($equipped.profileChanges[0].profile.stats.attributes.favorite_character-ne $character.Name){throw 'Test-account character equip did not persist'}}
  return @{liveFreeClaimsPersisted=$true;count=$claimed.Count;templates=$claimed;nativePurchaseUIVerified=$false;equippedForOriginalLocker=[bool]$character}
 }finally{
  if($gameToken){try{$null=Invoke-RestMethod -Method Delete -Uri ($Origin+'/account/api/oauth/sessions/kill') -Headers @{Authorization='Bearer '+$gameToken} -TimeoutSec 30}catch{}}
  if($deviceToken){try{$null=Invoke-RestMethod -Method Post -Uri ($Origin+'/api/device/logout') -Headers @{Authorization='Bearer '+$deviceToken} -ContentType 'application/json' -Body '{}' -TimeoutSec 30}catch{}}
  $deviceToken=$null;$gameToken=$null
 }
}
