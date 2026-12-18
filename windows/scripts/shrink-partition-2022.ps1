$ErrorActionPreference = 'Stop'

# Shrink the C: partition so the disk image can be truncated to IMAGE_TARGET_MIB
# (the qcow2 virtual size is reduced host-side by a shell-local post-processor
# after the build). Runs after the pagefile was removed and the machine rebooted,
# so pagefile.sys no longer blocks the shrink. The partition is left ending below
# the target disk size by a safety margin; the final pagefile policy is restored
# so the deployed VM recreates a managed pagefile on first boot.
$targetMiB = [int]$env:IMAGE_TARGET_MIB
if ($targetMiB -le 0) { throw 'IMAGE_TARGET_MIB is not set.' }

$marginBytes = 256MB
$part = Get-Partition -DriveLetter C
$targetPartitionBytes = ([int64]$targetMiB * 1MB) - $part.Offset - $marginBytes

# Consolidate files toward the start of the volume so it can shrink.
& defrag.exe C: /X /H /U
if ($LASTEXITCODE -ne 0) { throw "defrag consolidation failed with exit code $LASTEXITCODE." }

$supported = Get-PartitionSupportedSize -DriveLetter C
# Report the real floor so the smallest feasible disk_size can be chosen.
$floorMiB = [math]::Ceiling(($supported.SizeMin + $part.Offset + $marginBytes) / 1MB)
Write-Host ("Shrink floor: C: SizeMin={0} MiB, smallest feasible disk_size={1} MiB (target {2} MiB)." -f `
    [math]::Ceiling($supported.SizeMin / 1MB), $floorMiB, $targetMiB)

if ($targetPartitionBytes -lt $supported.SizeMin) {
    throw ("Cannot shrink C: to fit a {0} MiB disk: the installed OS needs at least {1} MiB. Raise disk_size." -f `
        $targetMiB, $floorMiB)
}

if ($part.Size -gt $targetPartitionBytes) {
    Resize-Partition -DriveLetter C -Size $targetPartitionBytes
}

# Restore the pagefile policy (file is recreated on the deployed VM's first boot).
$saved = Get-Content -LiteralPath 'C:\ProgramData\SolusVM\pagefile-policy.json' -Raw | ConvertFrom-Json
Get-CimInstance -ClassName Win32_ComputerSystem |
    Set-CimInstance -Property @{ AutomaticManagedPagefile = [bool]$saved.AutomaticManagedPagefile }

# Last build step to use the handoff directory: remove it so no build-time
# artifacts (the pagefile policy) remain in the shipped image.
Remove-Item -LiteralPath 'C:\ProgramData\SolusVM' -Recurse -Force -ErrorAction SilentlyContinue
