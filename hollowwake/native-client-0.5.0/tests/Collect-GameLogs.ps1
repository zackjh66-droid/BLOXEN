param([Parameter(Mandatory=$true)][string]$OutputDirectory,[Parameter(Mandatory=$true)][datetime]$Since,[Parameter(Mandatory=$true)][hashtable]$Roots)
. (Join-Path $PSScriptRoot 'Protect-GameLogSecrets.ps1')
# Only known game Saved/Logs locations, recently written text logs. No dumps,
# arbitrary directory recursion, memory, credentials or game assets are exported.
$records=@();$remaining=8
foreach($label in ($Roots.Keys|Sort-Object)){
 $root=$Roots[$label];if(!$root-or !(Test-Path -LiteralPath $root -PathType Container)){continue}
 foreach($file in (Get-ChildItem -LiteralPath $root -File -Filter '*.log'|Where-Object{$_.LastWriteTimeUtc-ge $Since.ToUniversalTime().AddSeconds(-2)-and !($_.Attributes-band [IO.FileAttributes]::ReparsePoint)}|Sort-Object LastWriteTimeUtc -Descending|Select-Object -First $remaining)){
  if($remaining-le 0){break};$remaining--
  $stream=[IO.File]::Open($file.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite-bor [IO.FileShare]::Delete)
  try{
   $tailBytes=[Math]::Min([long]1048576,$stream.Length);$null=$stream.Seek(-$tailBytes,[IO.SeekOrigin]::End);$buffer=[byte[]]::new([int]$tailBytes);$received=0
   while($received-lt $buffer.Length){$count=$stream.Read($buffer,$received,$buffer.Length-$received);if(!$count){break};$received+=$count}
   $text=[Text.Encoding]::UTF8.GetString($buffer,0,$received)
   if($tailBytes-lt $file.Length){$newline=$text.IndexOf("`n");if($newline-ge 0){$text=$text.Substring($newline+1)}}
   $text=Protect-GameLogSecrets $text
   $outputName=('game-log-'+$label+'-'+(8-$remaining)+'.log');$text|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory $outputName)
   $records+=@{location=$label;sourceBytes=$file.Length;exportedTailBytes=$tailBytes;writtenUtc=$file.LastWriteTimeUtc.ToString('o');output=$outputName}
  }finally{$stream.Dispose()}
 }
}
@{scope='Bounded recent actual game text logs; no loading-screen/lobby inference';files=$records}|ConvertTo-Json -Depth 5|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory 'game-logs-inventory.json')
