param([Parameter(Mandatory=$true)][string]$InputDirectory,
      [Parameter(Mandatory=$true)][string]$OutputDirectory,
      [Parameter(Mandatory=$true)][string]$RecipientPublicKey)
$ErrorActionPreference='Stop'
$audit=Get-Content (Join-Path $InputDirectory 'native-candidate-audit.json') -Raw|ConvertFrom-Json
if($audit.result-ne 'PASS signed native client, protected bridge and real application activation wired'-or $audit.build-ne '6.22-CL-4538154'-or $audit.packagedNativeCodeFiles-ne 11-or $audit.gameExecuted-or $audit.xboxTested){throw 'Native candidate audit does not authorize this private envelope'}
$packages=@(Get-ChildItem $InputDirectory -Recurse -File -Filter '*.msix')
if($packages.Count-ne 1-or (Get-FileHash $packages[0].FullName -Algorithm SHA256).Hash.ToLowerInvariant()-ne $audit.packageSha256){throw 'Exact audited signed native candidate missing'}
$stage=Join-Path $env:RUNNER_TEMP ('HollowwakeNative622Delivery-'+[Guid]::NewGuid().ToString('N'))
$zip=$stage+'.zip';New-Item -ItemType Directory $stage|Out-Null
try{
 foreach($path in @($packages[0].FullName,(Join-Path $InputDirectory 'HollowwakeExperiment.cer'),(Join-Path $InputDirectory 'INSTALL.txt'),(Join-Path $InputDirectory 'native-candidate-audit.json'))){Copy-Item $path $stage}
 $deps=Join-Path $stage 'Dependencies/x64';New-Item -ItemType Directory -Force $deps|Out-Null
 foreach($file in Get-ChildItem $InputDirectory -Recurse -File -Filter '*.appx'|Where-Object {$_.FullName-match '[\\/]Dependencies[\\/]x64[\\/]'}){
  $target=Join-Path $deps $file.Name;if(Test-Path $target){if((Get-FileHash $target).Hash-ne (Get-FileHash $file.FullName).Hash){throw 'Conflicting dependency packages'}}else{Copy-Item $file.FullName $target}
 }
 if(!(Get-ChildItem $deps -File)){throw 'Native launcher dependency packages absent'}
 [IO.Compression.ZipFile]::CreateFromDirectory($stage,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
 $plain=[IO.File]::ReadAllBytes($zip);$key=[Security.Cryptography.RandomNumberGenerator]::GetBytes(32);$nonce=[Security.Cryptography.RandomNumberGenerator]::GetBytes(12);$tag=[byte[]]::new(16);$cipher=[byte[]]::new($plain.Length)
 $aes=[Security.Cryptography.AesGcm]::new($key,16);$rsa=[Security.Cryptography.RSA]::Create()
 try{
  $rsa.ImportFromPem([IO.File]::ReadAllText($RecipientPublicKey))
  $aes.Encrypt($nonce,$plain,$cipher,$tag,[Text.Encoding]::UTF8.GetBytes('Hollowwake private client delivery v1'))
  $wrapped=$rsa.Encrypt($key,[Security.Cryptography.RSAEncryptionPadding]::OaepSHA256)
  function Hex([byte[]]$bytes){return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()}
  New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
  [IO.File]::WriteAllBytes((Join-Path $OutputDirectory 'Hollowwake-Private-Client.hwenc'),$cipher)
  $publicDer=$rsa.ExportSubjectPublicKeyInfo()
  @{format='HollowwakePrivateArtifact1';algorithm='AES-256-GCM';keyWrap='RSA-OAEP-SHA256';recipientSha256=(Hex $publicDer);nonce=[Convert]::ToBase64String($nonce);tag=[Convert]::ToBase64String($tag);wrappedKey=[Convert]::ToBase64String($wrapped);cipherSha256=(Hex $cipher);plainSha256=(Hex $plain);plainBytes=$plain.Length;codeCommit=$env:GITHUB_SHA;build='6.22-CL-4538154';gameExecuted=$false;xboxTested=$false;plaintextGameFilesPublic=$false}|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $OutputDirectory 'delivery.json')
 }finally{$aes.Dispose();$rsa.Dispose();[Array]::Clear($key,0,$key.Length);[Array]::Clear($plain,0,$plain.Length)}
}finally{Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue;Remove-Item $zip -Force -ErrorAction SilentlyContinue}
