$ErrorActionPreference = 'Stop'

# Remove the pagefile so C: can be shrunk (pagefile.sys is an unmovable file that
# blocks partition shrink) and so the captured image stays small. The original
# policy is saved and restored after the shrink; Windows recreates the pagefile
# on first boot of the deployed VM. A windows-restart MUST follow this script so
# the released pagefile.sys is actually deleted before the partition is shrunk.
$state = 'C:\ProgramData\SolusVM'
New-Item -ItemType Directory -Path $state -Force | Out-Null

$cs = Get-CimInstance -ClassName Win32_ComputerSystem
[ordered]@{ AutomaticManagedPagefile = [bool]$cs.AutomaticManagedPagefile } |
    ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $state 'pagefile-policy.json')

$cs | Set-CimInstance -Property @{ AutomaticManagedPagefile = $false }
Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue |
    ForEach-Object { $_ | Remove-CimInstance }
