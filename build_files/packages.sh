#!/bin/bash

set -ouex pipefail

if ! jq empty /ctx/packages.json 2>/dev/null; then
    echo "ERROR: packages.json contains syntax errors" >&2
    exit 1
fi

readarray -t INCLUDED_PACKAGES < <(jq -r '.include[]' /ctx/packages.json | sort -u)
readarray -t EXCLUDED_PACKAGES < <(jq -r '.exclude[]' /ctx/packages.json | sort -u)

if [[ "${#INCLUDED_PACKAGES[@]}" -gt 0 ]]; then
    dnf5 -y install --skip-unavailable "${INCLUDED_PACKAGES[@]}"
fi

if [[ "${#EXCLUDED_PACKAGES[@]}" -gt 0 ]]; then
    readarray -t EXCLUDED_PACKAGES < <(rpm -qa --queryformat='%{NAME}\n' "${EXCLUDED_PACKAGES[@]}")
fi

if [[ "${#EXCLUDED_PACKAGES[@]}" -gt 0 ]]; then
    dnf5 -y remove "${EXCLUDED_PACKAGES[@]}"
fi
