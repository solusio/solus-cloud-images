$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Bridge the September-2019 RTM servicing stack (10.0.17763.733) up to 17763.2061
# (KB5005112, the last standalone 1809/Server 2019 SSU) so the current combined
# SSU+LCU cumulative can install. Without this the 2019 base cannot ingest recent
# cumulative updates: they fail with CBS_E_NEW_SERVICING_STACK_REQUIRED (0x800f0823)
# and both the Microsoft.Update COM API and the windows-update provisioner loop
# forever on the cumulative. A windows-restart must follow so the new stack is active.
$url = 'https://catalog.s.download.windowsupdate.com/d/msdownload/update/software/secu/2021/08/windows10.0-kb5005112-x64_81d09dc6978520e1a6d44b3b15567667f83eba2c.msu'
$expected = '34E34AC2D0AA4477C04A49E0B159E130879B217BB0C91F4167D9A37B23210D59'
$msu = Join-Path $env:TEMP 'ssu-kb5005112.msu'

Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $msu
$hash = (Get-FileHash -Algorithm SHA256 -Path $msu).Hash
if ($hash -ne $expected) {
    throw "Servicing stack update checksum mismatch: expected $expected, got $hash"
}

$wusa = Start-Process -FilePath 'wusa.exe' -ArgumentList @("`"$msu`"", '/quiet', '/norestart') -Wait -PassThru
# 0 = installed, 3010 = installed (reboot required), 2359302 (0x240006) = already installed
if ($wusa.ExitCode -notin 0, 3010, 2359302) {
    throw "Servicing stack update installation failed with exit code $($wusa.ExitCode)."
}
