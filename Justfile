set unstable := true

image_name := "my-kinoite"
fedora_version := "44"
base_image := "quay.io/fedora-ostree-desktops/kinoite"

[private]
PODMAN := which("podman")

_default:
    @just --list

# Build the NVIDIA kmod on the host and save to kmod-output/
# Uses bootc usroverlay to temporarily make /usr writable — changes reset on reboot
build-kmod:
    #!/usr/bin/bash
    set -eou pipefail
    mkdir -p {{ justfile_dir() }}/kmod-output
    sudo bootc usroverlay 2>/dev/null || true
    OUTPUT_DIR={{ justfile_dir() }}/kmod-output \
        bash {{ justfile_dir() }}/build_files/build-kmod.sh

# Build the custom image
build:
    #!/usr/bin/bash
    set -eou pipefail
    if [[ -z "$(ls {{ justfile_dir() }}/kmod-output/*.rpm 2>/dev/null)" ]]; then
        echo "kmod-output/ has no RPMs — run 'just build-kmod' first"
        exit 1
    fi
    sudo {{ PODMAN }} build \
        --pull=newer \
        --cap-add=AUDIT_WRITE \
        --build-arg IMAGE_NAME={{ image_name }} \
        --build-arg FEDORA_MAJOR_VERSION={{ fedora_version }} \
        --tag localhost/{{ image_name }}:{{ fedora_version }} \
        .

# Remove the built image, all build cache, and build temp files
clean:
    #!/usr/bin/bash
    set -eou pipefail
    sudo {{ PODMAN }} rmi localhost/{{ image_name }}:{{ fedora_version }} || true
    sudo {{ PODMAN }} ps -a --storage --format '{{{{.ID}}' | xargs -r sudo {{ PODMAN }} rm --storage
    sudo {{ PODMAN }} image prune -f
    sudo {{ PODMAN }} builder prune -af
    sudo rm -rf /var/tmp/buildah-*

# Switch to the new image using bootc (first time)
switch:
    #!/usr/bin/bash
    set -eou pipefail
    sudo bootc switch --transport containers-storage \
        localhost/{{ image_name }}:{{ fedora_version }}

# Apply the latest build of the current image
upgrade:
    #!/usr/bin/bash
    set -eou pipefail
    sudo bootc upgrade
