param(
    [Parameter(Mandatory)]
    [ValidateSet('A:\unattend-2025-default.xml')]
    [string] $AnswerFile
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $AnswerFile)) {
    throw "Windows Server 2025 Sysprep answer file is missing: $AnswerFile"
}

# Give Packer time to acknowledge the command before Sysprep disables the WinRM account.
$taskName = 'Packer Windows Server 2025 Sysprep'
$command = "Unregister-ScheduledTask -TaskName '$taskName' -Confirm:`$false; & 'A:\sysprep2025.bat' '$AnswerFile'"
$action = New-ScheduledTaskAction -Execute "$PSHOME\powershell.exe" -Argument "-NoProfile -Command `"$command`""
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddSeconds(20)
# Sysprep must run in the build administrator's interactive session, never as SYSTEM.
$identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
if ($identity.IsSystem) {
    throw 'Windows Server 2025 Sysprep must run as the build administrator, not SYSTEM.'
}
$principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null
