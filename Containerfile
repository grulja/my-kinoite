ARG BASE_IMAGE="quay.io/fedora-ostree-desktops/kinoite"
ARG FEDORA_MAJOR_VERSION="45"

FROM scratch AS ctx
COPY /sys_files /sys_files
COPY /build_files /
COPY packages.json /
COPY kmod-output /kmod-output

FROM ${BASE_IMAGE}:${FEDORA_MAJOR_VERSION}

ARG IMAGE_NAME="kinoite"
ARG FEDORA_MAJOR_VERSION="45"

RUN --mount=type=bind,from=ctx,src=/,dst=/ctx \
    --mount=type=cache,target=/var/cache \
    --mount=type=cache,target=/var/log \
    --mount=type=tmpfs,target=/tmp \
    /ctx/install.sh && \
    KMOD_PATH=/ctx/kmod-output /ctx/nvidia-install.sh && \
    /ctx/initramfs.sh && \
    /ctx/post-install.sh

# bootc lint
RUN ["bootc", "container", "lint"]
