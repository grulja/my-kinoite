#!/usr/bin/bash

set -ouex pipefail

: "${KMOD_PATH:=/ctx/kmod-output}"

# Skip entirely if negativo17 nvidia repo isn't available for this release
if ! curl -sf "https://negativo17.org/repos/nvidia/fedora-$(rpm -E %fedora)/x86_64/repodata/repomd.xml" -o /dev/null 2>/dev/null; then
    echo "WARNING: negativo17 nvidia repo not available for Fedora $(rpm -E %fedora) — skipping NVIDIA install"
    exit 0
fi

# Add negativo17 nvidia repo
dnf5 config-manager addrepo --overwrite \
    --from-repofile="https://negativo17.org/repos/fedora-nvidia.repo" 2>/dev/null || true

# Install the kmod RPM and signed modules (skip if not yet built)
KMOD_RPMS="$(find "${KMOD_PATH}" -maxdepth 1 -name "kmod-nvidia*.rpm" 2>/dev/null)"
if [[ -n "${KMOD_RPMS}" ]]; then
    echo "${KMOD_RPMS}" | xargs rpm -ivh --nodeps

    KERNEL_VERSION="$(rpm -q --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)"
    if [[ -d "${KMOD_PATH}/signed" ]]; then
        cp -f "${KMOD_PATH}"/signed/*.ko.xz "/lib/modules/${KERNEL_VERSION}/extra/nvidia/"
        depmod "${KERNEL_VERSION}"
    fi
else
    echo "WARNING: No kmod RPMs found — building without NVIDIA kmod (run 'just build-kmod' after reboot)"
fi

# Install nvidia userspace drivers
# --skip-broken allows install without kmod (first build before kmod is ready)
dnf5 install -y --skip-broken --exclude=akmod-nvidia --exclude=dkms-nvidia --setopt=install_weak_deps=False \
    libnvidia-fbc \
    libva-nvidia-driver \
    nvidia-driver-common \
    nvidia-driver-cuda \
    nvidia-settings

# Disable nvidia repo (was only needed for install)
dnf5 config-manager setopt fedora-nvidia.enabled=0

# Force nvidia module loading to avoid black screen on boot
if [ -f /usr/lib/dracut/dracut.conf.d/99-nvidia.conf ]; then
    sed -i 's@omit_drivers@force_drivers@g' /usr/lib/dracut/dracut.conf.d/99-nvidia.conf
    sed -i 's@ nvidia @ i915 amdgpu nvidia @g' /usr/lib/dracut/dracut.conf.d/99-nvidia.conf
else
    echo 'force_drivers+=" i915 amdgpu nvidia nvidia-modeset nvidia-uvm nvidia-drm "' \
        > /usr/lib/dracut/dracut.conf.d/99-nvidia.conf
fi
