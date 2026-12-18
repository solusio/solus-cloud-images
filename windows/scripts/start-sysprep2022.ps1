param([switch] $Run)

$ErrorActionPreference = 'Stop'
$taskName = 'Packer Windows Server 2022 Sysprep'

# Run Sysprep in the build administrator's interactive session, never as SYSTEM.
# Launching Sysprep as SYSTEM (e.g. from a detached WinRM child) hangs the
# generalize pass, so Packer waits forever for a shutdown that never happens.
$identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
if ($identity.IsSystem) {
    throw 'Windows Server 2022 Sysprep must run as the build administrator, not SYSTEM.'
}

if ($Run) {
    # Let the WinRM shutdown command return cleanly before Sysprep tears the
    # session down, so Packer does not fail with an EOF/401 on the response.
    Start-Sleep -Seconds 10
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    & A:\sysprep.bat
    exit $LASTEXITCODE
}

$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$action = New-ScheduledTaskAction -Execute $powershell -Argument '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File A:\start-sysprep2022.ps1 -Run'
$principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Force | Out-Null
Start-ScheduledTask -TaskName $taskName
