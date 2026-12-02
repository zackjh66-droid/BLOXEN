param([Parameter(Mandatory=$true)][string]$PrivateDirectory,
      [Parameter(Mandatory=$true)][string]$ReportDirectory)
$ErrorActionPreference='Stop'
$sdk=Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\makeappx.exe" |
 Sort-Object FullName -Descending | Select-Object -First 1
if(!$sdk){throw 'Windows SDK MakeAppx unavailable; no packaging compatibility result'}
$output=Join-Path $env:RUNNER_TEMP 'HollowwakeNative622ManifestAssessment.appx'
$log=Join-Path $ReportDirectory 'makeappx-manifest-assessment.log'
try {
 # Keep the original manifest/schema/entry point/capabilities for this check.
 # No /nv, fabricated payload, signing, game execution or upload of the package.
 & $sdk.FullName pack /d $PrivateDirectory /p $output /h SHA256 /o 2>&1 |
  Tee-Object -FilePath $log
 $code=$LASTEXITCODE
 $result=@{build='6.22-CL-4538154';sdk=$sdk.Directory.Name;
  makeappxExitCode=$code;manifestValidationPassed=($code-eq 0);
  validationDisabled=$false;originalManifestChanged=$false;
  fullGameAssetsStaged=$false;nativeRuntimeDependenciesValidated=$false;
  gameExecuted=$false;xboxTested=$false;releasePackageProduced=$false;
  scope='Strict Windows SDK package metadata assessment; not a Dev Mode runtime proof or game release'}
 $result|ConvertTo-Json -Depth 4|Set-Content -Encoding UTF8 (Join-Path $ReportDirectory 'native-manifest-assessment.json')
 if($code-ne 0){throw "Original Xbox manifest validation failed: MakeAppx exit $code. See bounded SDK log; no game package released."}
} finally {
 if(Test-Path -LiteralPath $output){Remove-Item -LiteralPath $output -Force}
}
