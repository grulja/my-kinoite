# my-kinoite

Personal Fedora Kinoite bootc image based on `quay.io/fedora-ostree-desktops/kinoite:44`.

## What's included

- Fedora Kinoite base
- NVIDIA drivers (negativo17, open kernel modules, signed for Secure Boot)
- negativo17 multimedia codecs (ffmpeg, libheif, fdk-aac, etc.)
- Google Chrome
- Extra packages: kate, yakuake, yubikey tools, and more

## Prerequisites

- `just` installed
- `podman` installed
- MOK key enrolled for Secure Boot (see below)

## First-time setup

### Enroll the Secure Boot signing key

The NVIDIA kernel module must be signed with a key trusted by Secure Boot.
Generate and enroll the key once:

```bash
sudo kmodgenca -a
sudo mokutil --import /etc/pki/akmods/certs/public_key.der
```

Reboot — a blue MOK Manager screen will appear. Select **Enroll MOK** →
**Continue** → enter the password you set → reboot again.

## Workflow

### 1. Build the NVIDIA kernel module

This step builds and signs the NVIDIA kmod on the host using `bootc usroverlay`
(changes are temporary and reset on reboot). Only needed when the kernel or
NVIDIA driver version changes.

```bash
just build-kmod
```

The signed kmod RPM is saved to `kmod-output/`.

### 2. Build the image

```bash
just build
```

Builds the container image using `sudo podman`. The image lands in root's
container storage where bootc can access it. Automatically pulls a newer base
image if available.

### 3. Switch to the image (first time only)

```bash
just switch
```

Tells bootc to track `localhost/my-kinoite:44`. Reboot to apply.

### 4. Apply updates on subsequent rebuilds

```bash
just upgrade
```

Stages the newly built image for the next boot. Reboot to apply.

## Typical update cycle

When the kernel version hasn't changed:

```bash
just build
just upgrade
# reboot
```

When a new kernel is available (two-reboot process):

```bash
# 1. Build and apply the image with the new kernel (without kmod)
just build
just upgrade
# reboot — now running the new kernel

# 2. Build the kmod for the new kernel and rebuild the image
just build-kmod
just build
just upgrade
# reboot — now running the full image with signed NVIDIA kmod
```

The kmod must be built on the running kernel, so when the kernel changes,
the first reboot gets you on the new kernel, and the second applies the
image with the matching signed kmod.

## Cleanup

Remove the built image and all build cache:

```bash
just clean
```

This also removes stale buildah working containers and build temp files.
Note: `kmod-output/` is not cleaned — delete it manually if you want to
force a full kmod rebuild.
