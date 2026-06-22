#!/usr/bin/bash

set -ouex pipefail

: "${OUTPUT_DIR:=/output}"

sudo dnf5 config-manager addrepo --overwrite \
    --from-repofile="https://negativo17.org/repos/fedora-nvidia.repo" 2>/dev/null || true
sudo dnf5 config-manager setopt fedora-nvidia.enabled=1

KERNEL_VERSION="$(rpm -q --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)"

# Install build tools
sudo dnf5 install -y --refresh \
    "kernel-devel-${KERNEL_VERSION}" \
    akmods \
    gcc \
    make \
    elfutils-libelf-devel

# Remove any existing akmod-nvidia and leftover src.rpms
sudo rpm -e akmod-nvidia 2>/dev/null || true
sudo rm -f /usr/src/akmods/nvidia-kmod-*.src.rpm

# Install akmod-nvidia from negativo17 (disable RPM Fusion to avoid older version)
sudo dnf5 install -y --refresh --allowerasing --setopt=tsflags=noscripts \
    --disablerepo="rpmfusion*" akmod-nvidia

# Clean old output
rm -rf "${OUTPUT_DIR}"/kmod-nvidia*.rpm "${OUTPUT_DIR}"/signed/

# Build the kmod
akmodsbuild /usr/src/akmods/nvidia-kmod-*.src.rpm

# Move RPM to output
mkdir -p "${OUTPUT_DIR}"
find . -maxdepth 1 -name "kmod-nvidia*.rpm" -exec mv {} "${OUTPUT_DIR}/" \;

# Sign the modules (kmodtool doesn't trigger signing inside akmodsbuild)
SIGN_FILE="/usr/src/kernels/${KERNEL_VERSION}/scripts/sign-file"
PRIVATE_KEY="/etc/pki/akmods/private/private_key.priv"
PUBLIC_CERT="/etc/pki/akmods/certs/public_key.der"

SIGN_DIR="$(mktemp -d)"
cd "${SIGN_DIR}"
rpm2cpio "${OUTPUT_DIR}"/kmod-nvidia*.rpm | cpio -idm 2>/dev/null

for ko in $(find . -name "*.ko.xz"); do
    xz -d "$ko"
    sudo "${SIGN_FILE}" sha256 "${PRIVATE_KEY}" "${PUBLIC_CERT}" "${ko%.xz}"
    # Kernel module loader requires --check=crc32 (default xz uses crc64 which fails)
    sudo xz --check=crc32 "${ko%.xz}"
done

# Verify
SIGNER="$(modinfo -F signer "$(find . -name 'nvidia.ko.xz' -print -quit)")"
cd -
if [[ -z "${SIGNER}" ]]; then
    rm -rf "${SIGN_DIR}"
    echo "ERROR: Module signing failed" >&2
    exit 1
fi
echo "Modules signed by: ${SIGNER}"

# Save signed modules alongside the RPM
mkdir -p "${OUTPUT_DIR}/signed"
find "${SIGN_DIR}" -name "*.ko.xz" -exec cp {} "${OUTPUT_DIR}/signed/" \;
rm -rf "${SIGN_DIR}"

echo "Built kmod RPM + signed modules:"
ls "${OUTPUT_DIR}/"
ls "${OUTPUT_DIR}/signed/"
