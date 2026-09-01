#!/usr/bin/bash

set -ouex pipefail

# Copy System Files onto root
rsync -rvK /ctx/sys_files/ /

# make root's home
mkdir -p /var/roothome

# Install dnf5 if not installed
if ! rpm -q dnf5 >/dev/null; then
    rpm-ostree install dnf5 dnf5-plugins
fi

# Import Fedora GPG keys (base image may only have rawhide key imported)
rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-fedora-*-x86_64 2>/dev/null || true

# Enable updates-testing repo and upgrade all packages from it
dnf5 config-manager setopt updates-testing.enabled=1
dnf5 upgrade -y --refresh

# mitigate upstream packaging bug: https://bugzilla.redhat.com/show_bug.cgi?id=2332429
# swap the incorrectly installed OpenCL-ICD-Loader for ocl-icd, the expected package
dnf5 -y swap --repo='fedora' \
    OpenCL-ICD-Loader ocl-icd

# Add negativo17 multimedia repo for codec packages (ffmpeg, libheif, fdk-aac, etc.)
# Skip on releases without negativo17 support (e.g. F45/rawhide)
if curl -sf "https://negativo17.org/repos/multimedia/fedora-$(rpm -E %fedora)/x86_64/repodata/repomd.xml" -o /dev/null 2>/dev/null; then
    dnf5 config-manager addrepo --overwrite \
        --from-repofile="https://negativo17.org/repos/fedora-multimedia.repo" 2>/dev/null || true
fi

# OpenH264 from Cisco
dnf5 config-manager setopt fedora-cisco-openh264.enabled=1
dnf5 swap -y noopenh264 openh264 --repo=fedora-cisco-openh264 || true

# RPM Fusion free — full ffmpeg codecs when negativo17 isn't available
FRELEASE="$(rpm -E %fedora)"
dnf5 install -y \
    "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FRELEASE}.noarch.rpm" || true
dnf5 swap -y ffmpeg-free ffmpeg --allowerasing || true

# Remove Fedora Flatpak remote and add Flathub
dnf5 remove -y \
    fedora-flathub-remote

mkdir -p /etc/flatpak/remotes.d/
curl --retry 3 -Lo /etc/flatpak/remotes.d/flathub.flatpakrepo https://dl.flathub.org/repo/flathub.flatpakrepo

# Override Fedora's Flatpak service with one that sets up Flathub on first boot
if [ -f /usr/lib/systemd/system/flatpak-add-flathub-repos.service ]; then
    mv -f /usr/lib/systemd/system/flatpak-add-flathub-repos.service /usr/lib/systemd/system/flatpak-add-fedora-repos.service
fi

# Ensure /opt is a real directory (ostree has it as a symlink to /var/opt)
if [ -L /opt ]; then
    rm /opt
    mkdir -p /opt
fi

# Install packages from packages.json (includes exclude list which removes
# fedora-third-party and cascades to fedora-workstation-repositories)
/ctx/packages.sh

# Add third-party repos AFTER packages.sh — the exclude list removes
# fedora-third-party which cascades to fedora-workstation-repositories
# and its %postun cleans up repo files

# Google Chrome repo
cat > /etc/yum.repos.d/google-chrome.repo << 'REPO'
[google-chrome]
name=google-chrome
baseurl=https://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=https://dl.google.com/linux/linux_signing_key.pub
REPO

# NetBird repo
cat > /etc/yum.repos.d/netbird.repo << 'REPO'
[NetBird]
name=NetBird
baseurl=https://pkgs.netbird.io/yum/
enabled=1
gpgcheck=1
gpgkey=https://pkgs.netbird.io/yum/repodata/repomd.xml.key
repo_gpgcheck=1
REPO

# Install packages with problematic %post scriptlets separately
# Chrome: %post tries to import GPG key (rpm db lock)
# NetBird: %post tries to start systemd service
# Both fail non-critically in container builds
dnf5 install -y google-chrome-stable netbird netbird-ui || true

# TEMPORARY: GNOME desktop for testing week — remove after
dnf5 install -y @gnome-desktop

# use CoreOS' generator for emergency/rescue boot
# see detail: https://github.com/ublue-os/main/issues/653
CSFG=/usr/lib/systemd/system-generators/coreos-sulogin-force-generator
curl -sSLo ${CSFG} https://raw.githubusercontent.com/coreos/fedora-coreos-config/refs/heads/stable/overlay.d/05core/usr/lib/systemd/system-generators/coreos-sulogin-force-generator
chmod +x ${CSFG}
