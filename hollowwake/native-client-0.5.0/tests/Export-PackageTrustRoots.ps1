param([string]$PackageDirectory,[string]$OutputDirectory)
$ErrorActionPreference='Stop';New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
$result=Get-Content (Join-Path $PackageDirectory 'package-results.json') -Raw|ConvertFrom-Json
$audit=Get-Content (Join-Path $PackageDirectory 'package-metadata-audit.json') -Raw|ConvertFrom-Json
if($result.result-ne 'PASS compiled and development signature verified'-or !$result.gamePayloadIncluded-or $audit.result-ne 'PASS final signed metadata, catalog membership and payload hashes'-or $audit.payloadFilesChecked-ne 77){throw 'No verified signed real-client artifact authorizes roots publication'}
$package=@(Get-ChildItem -LiteralPath $PackageDirectory -Recurse -File -Filter '*.msix');if($package.Count-ne 1){throw 'Expected one signed private MSIX'}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z=[IO.Compression.ZipFile]::OpenRead($package[0].FullName)
try{
 $entry=$z.GetEntry('AppxManifest.xml');$reader=[IO.StreamReader]::new($entry.Open());try{[xml]$manifest=$reader.ReadToEnd()}finally{$reader.Dispose()}
 $id=$manifest.Package.Identity;if($id.Name-ne 'Hollowwake.NativeClientExperiment'-or $id.Publisher-ne 'CN=HollowwakeDevelopment'-or $id.ProcessorArchitecture-ne 'x64'){throw 'Private identity rejected'}
 if(!$z.GetEntry('HWADV.dll')){throw 'Required converted-client registry proxy absent'}
 $records=@();$index=0
 foreach($name in @('AppxBlockMap.xml','AppxSignature.p7x','AppxMetadata/CodeIntegrity.cat')){
  $entry=$z.GetEntry($name);if(!$entry){throw 'Signing footprint missing'};$hash=[Security.Cryptography.SHA256]::Create();$stream=$entry.Open()
  try{$digest=([BitConverter]::ToString($hash.ComputeHash($stream))).Replace('-','').ToLowerInvariant()}finally{$stream.Dispose();$hash.Dispose()}
  $index++;$records+=@{code=$index;bytes=$entry.Length;sha256=$digest}
 }
 @{version=[string]$id.Version;build='6.21-CL-4526925';family='Hollowwake.NativeClientExperiment_hhk4xxjdv8gbt';packageSha256=(Get-FileHash $package[0].FullName -Algorithm SHA256).Hash.ToLowerInvariant();payloadFiles=$audit.payloadFilesChecked;metadata=$records;signatureVerified=$true;finalMetadataVerified=$true;sourceCommit=$env:GITHUB_SHA}|ConvertTo-Json -Depth 5|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory 'release-roots.json')
}finally{$z.Dispose()}
