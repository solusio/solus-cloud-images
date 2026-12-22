# Used as restart_check_command after the update reboot. On the first boot after
# a cumulative update, TrustedInstaller finishes installing it and can then reboot
# the machine once more on its own ("Operating System: Upgrade (Planned)"), killing
# whatever runs at that moment (component store cleanup failed this way). Return
# only once TiWorker has been gone for 2 minutes.
$quiet = 0
while ($quiet -lt 4) {
    if (Get-Process TiWorker -ErrorAction SilentlyContinue) { $quiet = 0 } else { $quiet++ }
    Start-Sleep -Seconds 30
}
Write-Output 'Servicing is idle.'
