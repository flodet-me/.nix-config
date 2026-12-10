# Entry point: `winvm vscode setup` runs this with pwsh (the work: ./vscode.ps1).
param(
    [Parameter(Mandatory)][string]$Solution, [string]$Vm = 'default', [switch]$Remove, [string]$Project = '',
    [string]$SshExe = 'ssh', [string]$SshArgsJson = '[]', [Parameter(Mandatory)][string]$Targets   # JSON: pwsh -File can't take a list
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'vscode.ps1')
function Info([string]$m) { Write-Host "==> $m" }
function Note([string]$m) { Write-Host "    $m" }
function Die([string]$m) { throw $m }
$only = @(if ($Project) { $Project -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ } })
# Linux: Windows desktop apps build with EnableWindowsTargeting; -r win-x64 gives APP.exe
$buildArgs = @('-r', 'win-x64', '--self-contained', 'false', '-p:EnableWindowsTargeting=true',
               "-p:CustomAfterMicrosoftCommonTargets=$Targets", '-p:WinvmDeploy=true', '-p:WinvmProfile=')
$extra = @{ Run = '-p:WinvmDeployArgs=--run'; Service = '-p:WinvmDeployArgs=--service'; RunWait = '-p:WinvmDeployArgs=--run --wait'; ServiceWait = '-p:WinvmDeployArgs=--service --wait' }
$sshArgs = @($SshArgsJson | ConvertFrom-Json)
try {
    # VS Code: vsdbg matching the C# extension, source paths for it (Winvm.targets)
    Invoke-VsCodeSetup $Solution $Vm ([bool]$Remove) $only $SshExe $sshArgs ($buildArgs + '-p:WinvmVsdbg=true') $extra
}
catch { [Console]::Error.WriteLine("winvm: $($_.Exception.Message)"); exit 1 }
