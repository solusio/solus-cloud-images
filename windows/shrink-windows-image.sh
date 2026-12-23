#!/bin/bash
# Shrink a powered-off Windows qcow2 image (GPT, Windows volume is the last
# partition) to TARGET_MIB, offline on the build host. With TARGET_MIB=min the
# disk is cut to the smallest whole GiB that holds the volume's data plus
# HEADROOM_MIB of free space, so VMs can be created with the smallest disk.
#
# Windows' own volume shrink cannot move NTFS metadata such as $Mft::$BITMAP.
# Updates installed while the build disk is nearly full can leave it far out on
# the volume, so the in-guest floor ends up well above the data size.
# ntfsresize relocates that metadata, so it can shrink down to the data size.
#
# Usage: shrink-windows-image.sh IMAGE.qcow2 TARGET_MIB|min
set -euo pipefail

img=$1
target_mib=$2
sector=512
mib=$((1024 * 1024))
# Free space left on C: in min mode, for first boot (pagefile, logs) on a VM
# created with exactly the image's disk size.
headroom_mib=2048

# The last partition on the disk (highest start offset) must be the Windows volume.
read -r num start < <(guestfish --ro --format=qcow2 -a "$img" run : part-list /dev/sda |
    awk '/part_num:/ { n = $2 } /part_start:/ { if ($2 > s) { s = $2; best = n } } END { print best, s }')

# The paging and swap files are scratch space that Windows recreates at boot;
# dropping them keeps their stale contents out of the image and its size.
guestfish --format=qcow2 -a "$img" run : mount /dev/sda${num} / \
    : rm-f /pagefile.sys : rm-f /swapfile.sys : rm-f /hiberfil.sys : umount /

if [[ $target_mib == min ]]; then
    min_fs_bytes=$(guestfish --ro --format=qcow2 -a "$img" run : vfs-minimum-size /dev/sda${num})
    need_bytes=$((start + min_fs_bytes + headroom_mib * mib + mib))
    target_mib=$(((need_bytes + 1024 * mib - 1) / (1024 * mib) * 1024))
    echo "Volume data needs ${min_fs_bytes} bytes; smallest disk with ${headroom_mib} MiB headroom: ${target_mib} MiB."
fi

# End the partition 1 MiB before the end of the target disk; that leaves room
# for the backup GPT, which part-expand-gpt rewrites after the truncation.
part_end_bytes=$((target_mib * mib - mib))
fs_bytes=$((part_end_bytes - start))
end_sector=$((part_end_bytes / sector - 1))
if ((fs_bytes <= 0)); then
    echo "Target ${target_mib} MiB leaves no room for partition ${num} (starts at ${start} bytes)." >&2
    exit 1
fi

# parted (behind part-resize) refuses to shrink non-interactively, so the entry
# is recreated at the same start with its identity kept: the boot configuration
# finds the Windows volume by its partition GUID. The name is passed to parted,
# which needs its own quotes around a name with spaces.
read -r guid type attrs name < <(guestfish --ro --format=qcow2 -a "$img" run \
    : part-get-gpt-guid /dev/sda "$num" : part-get-gpt-type /dev/sda "$num" \
    : part-get-gpt-attributes /dev/sda "$num" : part-get-name /dev/sda "$num" | paste -sd' ')

echo "Shrinking partition ${num} (start ${start} bytes) to ${fs_bytes} bytes for a ${target_mib} MiB disk."
# ntfsresize refuses an unclean volume and a target below the data size.
guestfish --format=qcow2 -a "$img" <<EOF
run
ntfsresize /dev/sda${num} size:${fs_bytes}
part-del /dev/sda ${num}
part-add /dev/sda p $((start / sector)) ${end_sector}
part-set-gpt-guid /dev/sda ${num} ${guid}
part-set-gpt-type /dev/sda ${num} ${type}
part-set-gpt-attributes /dev/sda ${num} ${attrs}
part-set-name /dev/sda ${num} "'${name}'"
EOF

qemu-img resize --shrink "$img" "${target_mib}M"
guestfish --format=qcow2 -a "$img" run : part-expand-gpt /dev/sda
