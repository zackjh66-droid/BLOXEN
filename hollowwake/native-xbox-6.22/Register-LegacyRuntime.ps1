param([Parameter(Mandatory=$true)][string]$PackagePath)
$ErrorActionPreference='Stop'
# Appx deployment cmdlets require Windows PowerShell/.NET Framework, not pwsh.
$installed=Get-AppxPackage -Name 'Microsoft.VCLibs.110.00.UWPDesktop'|Where-Object {$_.Architecture-eq 'X64'-and $_.Version-ge [Version]'11.0.61135.0'-and $_.Publisher-eq 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US'}
if(!$installed){Add-AppxPackage -Path $PackagePath}
$verified=Get-AppxPackage -Name 'Microsoft.VCLibs.110.00.UWPDesktop'|Where-Object {$_.Architecture-eq 'X64'-and $_.Version-ge [Version]'11.0.61135.0'-and $_.Publisher-eq 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US'}
if(!$verified){throw 'Genuine legacy framework registration was not verified'}
Write-Output 'Verified actual Microsoft VC110 x64 framework registration on Windows builder; no Xbox deployment or game execution.'
