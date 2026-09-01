#!/usr/bin/bash

set -ouex pipefail

# Remove dnf5 versionlocks added during build
dnf5 versionlock clear

# Enable Update Timers
systemctl enable rpm-ostreed-automatic.timer

# TEMPORARY: Power off NVIDIA dGPU when no driver is available (F45, no negativo17 yet)
systemctl enable nvidia-gpu-poweroff.service 2>/dev/null || true

# Fix cjk fonts
ln -s "/usr/share/fonts/google-noto-sans-cjk-fonts" "/usr/share/fonts/noto-cjk"

# Cleanup
rm -rf /tmp/* || true
rm -rf /usr/etc
rm -rf /boot && mkdir /boot
find /var/* -maxdepth 0 -type d \! -name cache \! -name log -exec rm -rf {} \;
find /var/cache/* -maxdepth 0 -type d \! -name libdnf5 -exec rm -rf {} \;

mkdir -p /var/tmp
chmod -R 1777 /var/tmp

# Check to make sure important packages are present
/ctx/check-build.sh

# ostree checks
ostree container commit
