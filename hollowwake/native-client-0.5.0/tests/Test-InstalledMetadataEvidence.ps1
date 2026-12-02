param([Parameter(Mandatory=$true)][string]$InstalledRoot,[Parameter(Mandatory=$true)][string]$NativeLog,[Parameter(Mandatory=$true)][string]$OutputPath)
$ErrorActionPreference='Stop'
$text=Get-Content -LiteralPath $NativeLog -Raw
$files=@('AppxBlockMap.xml','AppxSignature.p7x','AppxMetadata\CodeIntegrity.cat');$records=@()
for($i=0;$i-lt $files.Count;$i++){
 $matches=[regex]::Matches($text,('(?m)^NATIVE_PACKAGE_METADATA code='+($i+1)+' bytes=([1-9][0-9]{0,6}) sha256=([a-f0-9]{64})\r?$'))
 if(!$matches.Count){throw ('No installed signing-metadata digest for fixed file '+($i+1))}
 $last=$matches[$matches.Count-1];$path=Join-Path $InstalledRoot $files[$i];$actual=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant();$bytes=(Get-Item -LiteralPath $path).Length
 if($last.Groups[2].Value-ne $actual-or [long]$last.Groups[1].Value-ne $bytes){throw ('Native metadata evidence differs from independently read installed file '+($i+1))}
 $records+=@{code=($i+1);bytes=$bytes;sha256=$actual}
}
if($text-notmatch '(?m)^NATIVE_DIAGNOSTIC code=915 flags=[01] registered=[0-9]+\r?$'){throw 'Actual installed package development/signature context was not recorded'}
@{result='PASS actual installed signing-metadata digests match independent file reads';files=$records;scope='Windows AppContainer native collector; no Xbox integrity verdict inferred';xboxTested=$false}|ConvertTo-Json -Depth 4|Set-Content -Encoding UTF8 $OutputPath
