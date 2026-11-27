param([Parameter(Mandatory=$true)][string]$InputRoot,[Parameter(Mandatory=$true)][string]$Manifest,[Parameter(Mandatory=$true)][string]$PublicKey,[Parameter(Mandatory=$true)][string]$OutputDirectory)
$ErrorActionPreference='Stop'
$m=Get-Content $Manifest -Raw|ConvertFrom-Json
$expected=@($m.files|Where-Object{$_.path-match '\.(exe|dll)$'})
$files=@(Get-ChildItem (Join-Path $InputRoot '6.21') -Recurse -File)
if(!$expected.Count-or $files.Count-ne $expected.Count){throw 'Verified code inventory count differs'}
foreach($f in $expected){$path=Join-Path $InputRoot $f.path;if(!(Test-Path $path)-or (Get-Item $path).Length-ne $f.bytes-or (Get-FileHash $path -Algorithm SHA256).Hash.ToLowerInvariant()-ne $f.sha256){throw 'Selected native input differs from original pinned file hash'}}
New-Item -ItemType Directory -Force $OutputDirectory|Out-Null
$zip=Join-Path $env:RUNNER_TEMP 'HollowwakeVerifiedCode.private.zip'
Compress-Archive -LiteralPath (Join-Path $InputRoot '6.21') -DestinationPath $zip -Force
if((Get-Item $zip).Length-gt 1073741824){throw 'Encrypted code archive exceeds bound'}
$plain=[IO.File]::ReadAllBytes($zip);$cipher=[byte[]]::new($plain.Length)
$key=[Security.Cryptography.RandomNumberGenerator]::GetBytes(32);$nonce=[Security.Cryptography.RandomNumberGenerator]::GetBytes(12);$tag=[byte[]]::new(16)
$rsa=[Security.Cryptography.RSA]::Create();$aes=[Security.Cryptography.AesGcm]::new($key,16)
try{
 $rsa.ImportFromPem([IO.File]::ReadAllText($PublicKey))
 $aes.Encrypt($nonce,$plain,$cipher,$tag,[Text.Encoding]::UTF8.GetBytes('Hollowwake private client delivery v1'))
 $wrapped=$rsa.Encrypt($key,[Security.Cryptography.RSAEncryptionPadding]::OaepSHA256)
 $hash={param($b)([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($b))).ToLowerInvariant()}
 [IO.File]::WriteAllBytes((Join-Path $OutputDirectory 'VerifiedCode.hwenc'),$cipher)
 @{format='HollowwakePrivateArtifact1';scope='Original hash-verified 6.21 native input files only; no game data or signed APPX';algorithm='AES-256-GCM';keyWrap='RSA-OAEP-SHA256';recipientSha256=(&$hash $rsa.ExportSubjectPublicKeyInfo());nonce=[Convert]::ToBase64String($nonce);tag=[Convert]::ToBase64String($tag);wrappedKey=[Convert]::ToBase64String($wrapped);cipherSha256=(&$hash $cipher);plainSha256=(&$hash $plain);plainBytes=$plain.Length;codeFiles=$expected.Count;codeCommit=$env:GITHUB_SHA;fortniteExecuted=$false;xboxTested=$false}|ConvertTo-Json|Set-Content (Join-Path $OutputDirectory 'code-delivery.json')
}finally{$rsa.Dispose();$aes.Dispose();[Array]::Clear($key);[Array]::Clear($plain);Remove-Item $zip -Force -ErrorAction SilentlyContinue}
