param([Parameter(Mandatory=$true)][string]$CrashRoot,[Parameter(Mandatory=$true)][string]$OutputDirectory,[Parameter(Mandatory=$true)][datetime]$Since)
# Only portable code locations from the original engine's own recent crash XML.
# Public output excludes XML, command lines, accounts, paths, dumps and raw
# registers/stack contents. A fixed recent dump can be preserved privately below.
. (Join-Path $PSScriptRoot 'Protect-GameLogSecrets.ps1')
$records=@();$privateRecords=@()
if(Test-Path -LiteralPath $CrashRoot -PathType Container){
 foreach($directory in (Get-ChildItem -LiteralPath $CrashRoot -Directory|Where-Object{!($_.Attributes-band [IO.FileAttributes]::ReparsePoint)}|Sort-Object LastWriteTimeUtc -Descending|Select-Object -First 2)){
  $path=Join-Path $directory.FullName 'CrashContext.runtime-xml';if(!(Test-Path -LiteralPath $path -PathType Leaf)){continue};$file=Get-Item -LiteralPath $path
  if($file.Length-gt 1048576-or $file.LastWriteTimeUtc-lt $Since.ToUniversalTime().AddSeconds(-2)-or ($file.Attributes-band [IO.FileAttributes]::ReparsePoint)){continue}
  $settings=[Xml.XmlReaderSettings]::new();$settings.DtdProcessing=[Xml.DtdProcessing]::Prohibit;$settings.XmlResolver=$null;$settings.MaxCharactersInDocument=1048576
  $reader=[Xml.XmlReader]::Create($path,$settings)
  try{
   $document=[Xml.XmlDocument]::new();$document.XmlResolver=$null;$document.Load($reader);$errorNode=$document.SelectSingleNode('//RuntimeProperties/ErrorMessage');$classification='unclassified'
   if($errorNode-and $errorNode.InnerText-match 'Attempt to process None/Default__Field before it has been added'){$classification='core-uobject-registration-order'}
   $reasonLength=0;$exceptionKind=$null;$crashKind=$null
   if($errorNode){$reasonLength=$errorNode.InnerText.Length;$known=[regex]::Match($errorNode.InnerText,'\bEXCEPTION_[A-Z_]{3,64}\b');if($known.Success){$exceptionKind=$known.Value}}
   $kindNode=$document.SelectSingleNode('//RuntimeProperties/CrashType');if($kindNode-and $kindNode.InnerText-in @('Crash','Assert','Ensure','GPUCrash','Hang','OutOfMemory')){$crashKind=$kindNode.InnerText}
   $frames=@();$addresses=@()
   foreach($field in @('PCallStack','CallStack')){
    $node=$document.SelectSingleNode('//RuntimeProperties/'+$field);if(!$node){continue};$text=$node.InnerText
    foreach($match in [regex]::Matches($text,'(?m)^\s*([A-Za-z0-9_.-]{1,96})\s+(0x[0-9A-Fa-f]{1,16})\s+\+\s+(0x[0-9A-Fa-f]{1,16})(?:\s|$)')|Select-Object -First 32){$frames+=@{module=$match.Groups[1].Value;imageBase=$match.Groups[2].Value;RVA=$match.Groups[3].Value}}
    foreach($match in [regex]::Matches($text,'\b0x[0-9A-Fa-f]{1,16}\b')|Select-Object -First 64){$addresses+=$match.Value}
   }
   $privateRecord=@{writtenUtc=$file.LastWriteTimeUtc.ToString('o')}
   foreach($field in @('ErrorMessage','CrashType','IsEnsure','IsAssert','PCallStack','CallStack')){
    $node=$document.SelectSingleNode('//RuntimeProperties/'+$field)
    if($node){$value=$node.InnerText;if($value.Length-gt 32768){$value=$value.Substring(0,32768)};$privateRecord[$field]=Protect-GameLogSecrets $value}
   }
   $privateRecords+=$privateRecord
   $records+=@{errorClass=$classification;errorMessageLength=$reasonLength;exceptionKind=$exceptionKind;crashKind=$crashKind;portableFrames=$frames;codeAddresses=$addresses;writtenUtc=$file.LastWriteTimeUtc.ToString('o')}
  }finally{$reader.Dispose()}
 }
}
@{scope='Recent original engine crash code locations only; no raw XML/dumps/secrets exported';records=$records}|ConvertTo-Json -Depth 7|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory 'engine-crash-code-locations.json')

# The engine's XML lacked usable frames at the observed Athena transition.
# Read only the standard dump's exception/module metadata and bounded code
# candidates. Public output excludes raw dumps, paths, account fields and memory.
$sinceUnix=([DateTimeOffset]$Since.ToUniversalTime()).ToUnixTimeMilliseconds()/1000.0
& python (Join-Path $PSScriptRoot 'read_game_minidump_code.py') --root $CrashRoot --since $sinceUnix --output (Join-Path $OutputDirectory 'minidump-code-locations.json')
if($LASTEXITCODE-ne 0){throw 'Original engine minidump code-metadata extraction failed'}

if($privateRecords.Count-and $env:RUNNER_TEMP){
 $privateRoot=Join-Path $env:RUNNER_TEMP 'HollowwakePrivateCrashEvidence';New-Item -ItemType Directory -Force $privateRoot|Out-Null
 @{scope='Bounded original-engine error fields; excludes command line, accounts, environment and raw dumps';records=$privateRecords}|ConvertTo-Json -Depth 5|Set-Content -Encoding UTF8 (Join-Path $privateRoot 'engine-error.json')
}

# Preserve at most one recent standard engine dump privately. It can contain
# game data/session material and must NEVER enter public artifacts or downloads.
# Only the existing recipient-encrypted delivery exporter can select this file.
if($env:RUNNER_TEMP-and (Test-Path -LiteralPath $CrashRoot)){
 $dump=Get-ChildItem -LiteralPath $CrashRoot -Directory|Where-Object{!($_.Attributes-band [IO.FileAttributes]::ReparsePoint)}|ForEach-Object{Get-ChildItem -LiteralPath $_.FullName -File -Filter '*.dmp'}|Where-Object{$_.LastWriteTimeUtc-ge $Since.ToUniversalTime().AddSeconds(-2)-and $_.Length-gt 0-and $_.Length-le 134217728-and !($_.Attributes-band [IO.FileAttributes]::ReparsePoint)}|Sort-Object LastWriteTimeUtc -Descending|Select-Object -First 1
 if($dump){$privateRoot=Join-Path $env:RUNNER_TEMP 'HollowwakePrivateCrashEvidence';New-Item -ItemType Directory -Force $privateRoot|Out-Null;Copy-Item -LiteralPath $dump.FullName -Destination (Join-Path $privateRoot 'engine.dmp')}
}
