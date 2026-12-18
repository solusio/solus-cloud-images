# Shrinks the Windows component store (WinSxS) after all updates are installed.
#
# A fully-patched Windows keeps the superseded (old) version of every component
# the cumulative updates replaced so the updates stay uninstallable. On 2019/2022
# that is several GB of dead weight occupying the exact free space the later
# shrink-partition step needs. /ResetBase deletes those superseded versions and
# makes the installed updates the new, non-uninstallable baseline. Without this
# the disk cannot be compacted to the small target.
#
# ScanHealth gates the cleanup: we never /ResetBase a corrupt store. DISM output
# stays on the build console only; nothing is written to disk, so no report
# files remain in the shipped image.
$ErrorActionPreference = 'Stop'

$health = (& dism.exe /English /Online /Cleanup-Image /ScanHealth) -join "`n"
if ($LASTEXITCODE -ne 0 -or $health -notmatch 'No component store corruption detected') {
    throw "Component store health verification failed: $health"
}

# /ResetBase makes the captured updates the new, non-uninstallable baseline.
& dism.exe /English /Online /Cleanup-Image /StartComponentCleanup /ResetBase /NoRestart
if ($LASTEXITCODE -notin 0, 3010) {
    throw "Component store cleanup failed with exit code $LASTEXITCODE."
}
