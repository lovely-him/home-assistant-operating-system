#!/bin/bash
#
# setup_env.sh - Check and prepare the host environment for running the
# HAOS QEMU integration tests (tests/).
#
# Checks the presence of the test toolchain (QEMU, OVMF, KVM support and
# permissions, python3, the test venv) and the test disk image. Missing
# system packages are installed via apt (Debian/Ubuntu), the KVM udev rule is
# written (same as upstream CI), and a newer OVA image found in output/images/
# is copied/extracted into tests/haos.qcow2.
#
# Usage:
#   sudo ./setup_env.sh                  # check, then fix after confirmation
#   sudo ./setup_env.sh --check-only     # only report, change nothing
#   sudo ./setup_env.sh --force          # skip overwrite confirmation
#
# NOTE: must run as root (use sudo). Ownership of created/updated files is
# restored to the user that invoked sudo (SUDO_USER).

set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}" || exit 1
REPO_ROOT="$(cd .. && pwd)"

TEST_IMG="${SCRIPT_DIR}/haos.qcow2"
VENV_DIR="${SCRIPT_DIR}/venv"
OUTPUT_IMAGES="${REPO_ROOT}/output/images"
KVM_RULE="/etc/udev/rules.d/99-kvm4all.rules"
OVMF_PATH="/usr/share/ovmf/OVMF.fd"
QEMU_BIN="/usr/bin/qemu-system-x86_64"
META_FILE="${REPO_ROOT}/buildroot-external/meta"
ARTIFACTS_URL="https://os-artifacts.home-assistant.io"

# apt packages needed for the QEMU tests
APT_PACKAGES=(qemu-system-x86 ovmf)

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------
CHECK_ONLY=false
FORCE=false

usage() {
    sed -n '2,16p' "${BASH_SOURCE[0]}"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --check-only) CHECK_ONLY=true ;;
        --force) FORCE=true ;;
        -h|--help) usage; exit 0 ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
    shift
done

# Owner to restore file ownership to (the user who invoked sudo)
OWNER="${SUDO_USER:-$USER}"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
info()  { printf '\033[0;34m%s\033[0m\n' "$*"; }
ok()    { printf '\033[0;32m  [ OK ]\033[0m %s\n' "$*"; }
warn()  { printf '\033[0;33m  [ WARN ]\033[0m %s\n' "$*"; }
fail()  { printf '\033[0;31m  [ FAIL ]\033[0m %s\n' "$*"; }

# Find the newest haos_ova-*.qcow2(.xz) image in output/images (by mtime).
find_newest_ova_image() {
    local f newest=""
    for f in "${OUTPUT_IMAGES}"/haos_ova-*.qcow2*; do
        [ -f "$f" ] || continue
        if [ -z "$newest" ] || [ "$f" -nt "$newest" ]; then
            newest="$f"
        fi
    done
    printf '%s\n' "$newest"
}

# ---------------------------------------------------------------------------
# Checks - each sets ST[name]=ok|missing and MSG[name]
# ---------------------------------------------------------------------------
declare -A ST
declare -A MSG

mark_ok()      { ST[$1]="ok";      MSG[$1]="$2"; }
mark_missing() { ST[$1]="missing"; MSG[$1]="$2"; }

check_distro() {
    if grep -qiE '^(debian|ubuntu)' /etc/os-release 2>/dev/null; then
        mark_ok distro "Debian/Ubuntu (apt)"
    else
        mark_missing distro "not Debian/Ubuntu - please install qemu-system-x86 and ovmf manually"
    fi
}

check_qemu() {
    if [ -x "${QEMU_BIN}" ] || command -v qemu-system-x86_64 >/dev/null 2>&1; then
        mark_ok qemu "${QEMU_BIN}"
    else
        mark_missing qemu "${QEMU_BIN} (package: qemu-system-x86)"
    fi
}

check_ovmf() {
    if [ -f "${OVMF_PATH}" ]; then
        mark_ok ovmf "${OVMF_PATH}"
    else
        mark_missing ovmf "${OVMF_PATH} (package: ovmf)"
    fi
}

check_kvm() {
    if [ -e /dev/kvm ] && grep -qE '(vmx|svm)' /proc/cpuinfo; then
        mark_ok kvm "/dev/kvm + CPU virtualization flags"
    else
        mark_missing kvm "/dev/kvm or CPU virtualization not available (cannot auto-fix)"
    fi
}

check_kvm_rule() {
    if [ -f "${KVM_RULE}" ] && grep -q 'MODE="0666"' "${KVM_RULE}"; then
        mark_ok kvmrule "${KVM_RULE}"
    else
        mark_missing kvmrule "${KVM_RULE} (needed for unprivileged KVM access)"
    fi
}

check_python() {
    if command -v python3 >/dev/null 2>&1 \
        && python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
        mark_ok python "python3 $(python3 --version 2>&1 | awk '{print $2}')"
    else
        mark_missing python "python3 >= 3.8 required"
    fi
}

check_venv() {
    if [ -x "${VENV_DIR}/bin/python" ] && "${VENV_DIR}/bin/python" -c 'import labgrid' >/dev/null 2>&1; then
        mark_ok venv "${VENV_DIR} (labgrid importable)"
    else
        mark_missing venv "${VENV_DIR} or labgrid missing - run ./run_tests.sh"
    fi
}

check_image() {
    if [ -f "${TEST_IMG}" ]; then
        mark_ok image "${TEST_IMG}"
    else
        mark_missing image "${TEST_IMG} missing"
    fi
}

# True when output/images contains a haos_ova image newer than tests/haos.qcow2
NEWEST_SRC=""
check_newer_output() {
    NEWEST_SRC="$(find_newest_ova_image)"
    if [ -n "${NEWEST_SRC}" ] && { [ ! -f "${TEST_IMG}" ] || [ "${NEWEST_SRC}" -nt "${TEST_IMG}" ]; }; then
        mark_missing newer "${NEWEST_SRC} is newer than ${TEST_IMG}"
    else
        mark_ok newer "no newer OVA image in output/"
    fi
}

run_all_checks() {
    check_distro
    check_qemu
    check_ovmf
    check_kvm
    check_kvm_rule
    check_python
    check_venv
    check_image
    check_newer_output
}

report() {
    local name
    for name in distro qemu ovmf kvm kvmrule python venv image newer; do
        if [ "${ST[$name]}" = "ok" ]; then
            ok "${MSG[$name]}"
        else
            fail "${MSG[$name]}"
        fi
    done
}

# ---------------------------------------------------------------------------
# Fix actions
# ---------------------------------------------------------------------------
install_packages() {
    info "Installing: ${APT_PACKAGES[*]}"
    apt-get update
    apt-get install -y "${APT_PACKAGES[@]}"
}

install_kvm_rule() {
    info "Writing KVM udev rule (same as upstream CI)"
    echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' > "${KVM_RULE}"
    udevadm control --reload-rules
    udevadm trigger --name-match=kvm
}

# Copy/extract the newest OVA image from output/images into tests/haos.qcow2
update_image() {
    local src="${NEWEST_SRC}"
    local tmp="${TEST_IMG}.tmp"

    if [ -f "${TEST_IMG}" ] && ! $FORCE; then
        read -r -p "Overwrite existing ${TEST_IMG}? [y/N] " ans
        if [[ ! "$ans" =~ ^[yY] ]]; then
            echo "Skipping image update."
            return 0
        fi
    fi

    if [[ "${src}" == *.xz ]]; then
        info "Extracting ${src}"
        xz -dc "${src}" > "${tmp}"
    else
        info "Copying ${src}"
        cp "${src}" "${tmp}"
    fi
    mv "${tmp}" "${TEST_IMG}"
    chown "${OWNER}:${OWNER}" "${TEST_IMG}" 2>/dev/null || true
    ok "Image ready: ${TEST_IMG}"
}

# Download the OVA image from os-artifacts (used when no output/ image exists)
download_image() {
    local version=""
    # shellcheck disable=SC1090,SC1091
    source "${META_FILE}"
    version="${VERSION_MAJOR}.${VERSION_MINOR}"

    read -r -p "Version to download [${version}]: " v
    [ -n "$v" ] && version="$v"
    if [[ ! "$version" =~ ^[0-9]+\.[0-9]+$ ]]; then
        fail "Invalid version format: ${version}"
        return 1
    fi

    local url="${ARTIFACTS_URL}/${version}/haos_ova-${version}.qcow2.xz"
    local xzfile="${SCRIPT_DIR}/haos_ova-${version}.qcow2.xz"
    local tmp="${TEST_IMG}.tmp"
    local avail_kb
    avail_kb="$(df -Pk "${SCRIPT_DIR}" | awk 'NR==2 {print $4}')"
    if [ "${avail_kb:-0}" -lt 5242880 ]; then
        warn "Only ${avail_kb} KB free on ${SCRIPT_DIR} - the image may be large"
    fi

    info "Downloading ${url}"
    if ! curl -fSL --retry 3 -o "${xzfile}" "${url}"; then
        fail "Download failed: ${url}"
        return 1
    fi

    # Optional checksum: verify if a .sha256 file is published, skip otherwise
    if curl -fsSL --max-time 20 -o "${xzfile}.sha256" "${url}.sha256"; then
        local expected actual
        expected="$(awk '{print $1}' "${xzfile}.sha256")"
        actual="$(sha256sum "${xzfile}" | awk '{print $1}')"
        if [ -n "$expected" ] && [ "$expected" != "$actual" ]; then
            fail "SHA256 mismatch for ${xzfile}"
            rm -f "${xzfile}" "${xzfile}.sha256"
            return 1
        fi
        ok "SHA256 verified"
        rm -f "${xzfile}.sha256"
    else
        warn "No .sha256 published, skipping verification"
        rm -f "${xzfile}.sha256"
    fi

    info "Extracting to ${TEST_IMG}"
    xz -dc "${xzfile}" > "${tmp}"
    rm -f "${xzfile}"
    mv "${tmp}" "${TEST_IMG}"
    chown "${OWNER}:${OWNER}" "${TEST_IMG}" 2>/dev/null || true
    ok "Image ready: ${TEST_IMG}"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
if [ "$(id -u)" -ne 0 ]; then
    echo "This script must be run as root. Use: sudo $0 [--check-only] [--force]" >&2
    exit 1
fi

info "== Checking host environment for HAOS QEMU tests =="
run_all_checks
report

if $CHECK_ONLY; then
    info "== Check-only mode: nothing was changed =="
    exit 0
fi

# Build the list of actions to perform
ACTIONS=()
if [ "${ST[qemu]}" != "ok" ] || [ "${ST[ovmf]}" != "ok" ]; then
    ACTIONS+=(install_packages)
fi
if [ "${ST[kvmrule]}" != "ok" ]; then
    ACTIONS+=(install_kvm_rule)
fi
if [ "${ST[newer]}" != "ok" ]; then
    ACTIONS+=(update_image)
fi
if [ "${ST[image]}" != "ok" ] && [ -z "${NEWEST_SRC}" ]; then
    ACTIONS+=(download_image)
fi

if [ ${#ACTIONS[@]} -eq 0 ]; then
    echo
    info "Everything looks good. Run: cd tests && ./run_tests.sh"
    exit 0
fi

echo
info "== Planned actions =="
for a in "${ACTIONS[@]}"; do
    case "$a" in
        install_packages) echo "  - apt install: ${APT_PACKAGES[*]}" ;;
        install_kvm_rule) echo "  - write KVM udev rule + reload" ;;
        update_image)     echo "  - copy/extract ${NEWEST_SRC} -> ${TEST_IMG}" ;;
        download_image)   echo "  - download OVA image from ${ARTIFACTS_URL}" ;;
    esac
done

read -r -p "Proceed? [y/N] " ans
if [[ ! "$ans" =~ ^[yY] ]]; then
    echo "Aborted. Nothing changed."
    exit 1
fi

for a in "${ACTIONS[@]}"; do
    case "$a" in
        install_packages) install_packages ;;
        install_kvm_rule) install_kvm_rule ;;
        update_image)     update_image ;;
        download_image)   download_image ;;
    esac
done

echo
info "== Re-checking =="
run_all_checks
report
info "Done. Run: cd tests && ./run_tests.sh"
