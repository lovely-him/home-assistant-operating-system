#!/bin/bash
# haos-k11c.sh — KICKPI K11C（rk3566_k11c）镜像构建与烧录工具
#
# 用法:
#   ./scripts/haos-k11c.sh build [--no-core] [--force]
#   ./scripts/haos-k11c.sh flash [--core|--std] [--yes]
#   ./scripts/haos-k11c.sh check
#   ./scripts/haos-k11c.sh --help
#
# 子命令:
#   build  构建镜像并归档到 release/
#   flash  把 release/ 中的镜像写入板载 eMMC（板端需处于 Maskrom 模式）
#   check  检查构建/烧录依赖、板端状态、产物与磁盘空间
#
# 说明:
#   构建变体由 make 变量 HASSIO_CORE_FULL 控制（默认 y）。该变量的改动不会
#   自动触发 hassio 包重建，且 version.json 在 configure 阶段生成，因此切换
#   变体时必须 hassio-dirclean。脚本通过读取 build/hassio-1.0.0/version.json
#   的 .core 字段判断上次构建的变体，仅在变体不匹配时清理。
#
#   烧录依赖 rkdeveloptool（apt-get install rkdeveloptool），且只在烧录命令
#   上使用 sudo，构建部分仍以当前用户身份在容器内运行。
set -euo pipefail

# ── 路径与常量 ──
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "${SCRIPT_DIR}")"
TARGET="rk3566_k11c"
OUT_DIR="output/${TARGET}"
LOG_DIR="${OUT_DIR}/.tmp/logs"
IMAGE_DIR="${OUT_DIR}/images"
FLASH_DIR="${OUT_DIR}/.flash"
RELEASE_DIR="release"
LOADER="${REPO_DIR}/buildroot-external/board/rockchips/rk3566_k11c/loader/rk356x_spl_loader_v1.25.114.bin"
MASKROM_VID_PID="2207:350a"
LOADER_VID_PID="2207:350b"
MIN_FREE_GB=7

COMMAND=""
CORE_FULL="y"
FORCE="n"
VARIANT="core"
VARIANT_SET="n"
ASSUME_YES="n"

# ── 函数 ──
usage() {
    cat <<'EOF'
用法: ./scripts/haos-k11c.sh <命令> [选项]

命令:
  build [--no-core] [--force]      构建镜像并归档到 release/
                                    默认预载完整 Home Assistant Core
  flash [--core|--std] [--yes]     烧录到板载 eMMC（板端需处于 Maskrom 模式）
                                    默认烧录 release/ 中的 core 版
  check                            检查依赖、板端状态、产物与磁盘空间

选项:
  --no-core   build: 不预载 Core（镜像仅几百 MB，首启联网拉取）
  --force     build: 强制清理 hassio 并重建 data 分区
  --core      flash: 烧录 core 版（默认）
  --std       flash: 烧录 std 版
  --yes       flash: 跳过覆盖 eMMC 的确认
  -h, --help  显示本帮助

示例:
  ./scripts/haos-k11c.sh build              # 构建 core 版镜像
  ./scripts/haos-k11c.sh build --no-core    # 构建精简版镜像
  ./scripts/haos-k11c.sh build --force      # 强制重建 data 分区
  ./scripts/haos-k11c.sh check              # 检查环境与板端状态
  ./scripts/haos-k11c.sh flash              # 烧录 core 版
  ./scripts/haos-k11c.sh flash --std --yes  # 烧录 std 版并跳过确认

产物:
  release/haos_rk3566_k11c-<ver>-core.img.xz
  release/haos_rk3566_k11c-<ver>-std.img.xz
  release/haos_rk3566_k11c-<ver>.raucb       （OTA 包，不能直接烧录）
  解压缓存: output/rk3566_k11c/.flash/
EOF
}

log() {
    printf '\n\033[1m▶ %s\033[0m\n' "$*" >&2
}

ok() {
    printf '\033[0;32m  [ OK ]\033[0m %s\n' "$*"
}

warn() {
    printf '\033[0;33m  [WARN]\033[0m %s\n' "$*"
}

fail() {
    printf '\033[0;31m  [FAIL]\033[0m %s\n' "$*"
}

die() {
    printf '\033[0;31m错误: %s\033[0m\n' "$*" >&2
    exit 1
}

has_cmd() {
    command -v "$1" >/dev/null 2>&1
}

parse_args() {
    [ $# -gt 0 ] || { usage; exit 1; }

    case "$1" in
        build|flash|check)
            COMMAND="$1"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "未知命令: $1（用 --help 查看用法）"
            ;;
    esac

    while [ $# -gt 0 ]; do
        case "$1" in
            --no-core) CORE_FULL="n" ;;
            --force)   FORCE="y" ;;
            --yes|-y)  ASSUME_YES="y" ;;
            --core)
                if [ "${VARIANT_SET}" = "y" ] && [ "${VARIANT}" != "core" ]; then
                    die "--core 与 --std 不能同时使用"
                fi
                VARIANT="core"
                VARIANT_SET="y"
                ;;
            --std)
                if [ "${VARIANT_SET}" = "y" ] && [ "${VARIANT}" != "std" ]; then
                    die "--core 与 --std 不能同时使用"
                fi
                VARIANT="std"
                VARIANT_SET="y"
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                die "未知参数: $1（用 --help 查看用法）"
                ;;
        esac
        shift
    done
}

# --- 构建 ---

run_make() {
    ( cd "${REPO_DIR}" && "${SCRIPT_DIR}/enter.sh" bash -c "make O=${OUT_DIR} $1" )
}

configure_target() {
    log "确保 ${OUT_DIR} 使用 ${TARGET}_defconfig"
    run_make "${TARGET}-config"
}

wanted_variant() {
    if [ "${CORE_FULL}" = "y" ]; then
        printf 'core'
    else
        printf 'std'
    fi
}

current_variant() {
    local version_json core
    version_json="${REPO_DIR}/${OUT_DIR}/build/hassio-1.0.0/version.json"

    # 从未构建过 hassio，无历史记录可比较
    [ -f "${version_json}" ] || return 0
    # 无 jq 时无法可靠解析 JSON，交由调用方保守处理
    has_cmd jq || return 0

    core="$(jq -r '.core // empty' "${version_json}" 2>/dev/null || true)"
    [ -n "${core}" ] || return 0

    if [ "${core}" = "landingpage" ]; then
        printf 'std'
    else
        printf 'core'
    fi
}

clean_hassio() {
    log "清理 hassio 包（强制重建 data 分区）"
    run_make "hassio-dirclean"
}

maybe_clean_hassio() {
    local current wanted
    wanted="$(wanted_variant)"

    if [ "${FORCE}" = "y" ]; then
        log "已指定 --force，强制重建 hassio"
        clean_hassio
        return
    fi

    current="$(current_variant)"
    if [ -z "${current}" ]; then
        log "无法判断已有构建变体（未构建过或缺少 jq），执行一次清理以确保一致"
        clean_hassio
        return
    fi

    if [ "${current}" = "${wanted}" ]; then
        log "已有构建变体为 ${current}，与目标一致，跳过 hassio 清理"
        return
    fi

    log "构建变体从 ${current} 切换为 ${wanted}，需清理 hassio"
    clean_hassio
}

build_image() {
    local kind log_file
    kind="$(wanted_variant)"
    log_file="${LOG_DIR}/build-$(date +%Y%m%d-%H%M%S)-${kind}.log"
    mkdir -p "${REPO_DIR}/${LOG_DIR}"
    log "构建 ${TARGET}（HASSIO_CORE_FULL=${CORE_FULL}），日志: ${log_file}"
    ( cd "${REPO_DIR}" && "${SCRIPT_DIR}/enter.sh" bash -c \
        "make O=${OUT_DIR} ${TARGET} HASSIO_CORE_FULL=${CORE_FULL} 2>&1 | tee ${log_file}" )
}

collect_artifacts() {
    local kind src ver found
    found=0
    kind="$(wanted_variant)"
    mkdir -p "${REPO_DIR}/${RELEASE_DIR}"
    for src in "${REPO_DIR}/${IMAGE_DIR}/haos_${TARGET}"-*.img.xz; do
        [ -e "${src}" ] || continue
        ver="$(basename "${src}" .img.xz)"
        ver="${ver#haos_${TARGET}-}"
        cp -f "${src}" "${REPO_DIR}/${RELEASE_DIR}/haos_${TARGET}-${ver}-${kind}.img.xz"
        found=1
    done
    for src in "${REPO_DIR}/${IMAGE_DIR}/haos_${TARGET}"-*.raucb; do
        [ -e "${src}" ] || continue
        cp -f "${src}" "${REPO_DIR}/${RELEASE_DIR}/"
        found=1
    done
    [ "${found}" -eq 1 ] || die "未找到构建产物（${IMAGE_DIR}）"
}

report_artifacts() {
    log "构建完成，产物已归档到 ${RELEASE_DIR}/"
    ls -lh "${REPO_DIR}/${RELEASE_DIR}/haos_${TARGET}"-*
}

cmd_build() {
    has_cmd docker || die "未找到 docker 命令"
    [ -x "${SCRIPT_DIR}/enter.sh" ] || die "未找到可执行的 ${SCRIPT_DIR}/enter.sh"

    configure_target
    maybe_clean_hassio
    build_image
    collect_artifacts
    report_artifacts
}

# --- 烧录 ---

board_state() {
    local usb_list
    if ! has_cmd lsusb; then
        printf 'unknown'
        return 0
    fi
    usb_list="$(lsusb 2>/dev/null || true)"

    if printf '%s\n' "${usb_list}" | grep -qi "${MASKROM_VID_PID}"; then
        printf 'maskrom'
    elif printf '%s\n' "${usb_list}" | grep -qi "${LOADER_VID_PID}"; then
        printf 'loader'
    else
        printf 'none'
    fi
}

free_gb() {
    df -BG --output=avail "${REPO_DIR}" 2>/dev/null | tail -1 | tr -dc '0-9'
}

pick_image() {
    local latest="" candidate
    for candidate in "${REPO_DIR}/${RELEASE_DIR}/haos_${TARGET}"-*-"${VARIANT}".img.xz; do
        [ -e "${candidate}" ] || continue
        if [ -z "${latest}" ] || [ "${candidate}" -nt "${latest}" ]; then
            latest="${candidate}"
        fi
    done
    printf '%s' "${latest}"
}

ensure_extracted() {
    local src="$1" base dst
    base="$(basename "${src}" .xz)"
    dst="${REPO_DIR}/${FLASH_DIR}/${base}"
    mkdir -p "${REPO_DIR}/${FLASH_DIR}"

    if [ -f "${dst}" ] && [ "${dst}" -nt "${src}" ]; then
        log "复用已解压镜像: ${dst#"${REPO_DIR}"/}"
    else
        log "解压镜像到 ${dst#"${REPO_DIR}"/}（请确保有足够磁盘空间）"
        xz -dc "${src}" > "${dst}.tmp"
        mv -f "${dst}.tmp" "${dst}"
    fi
    printf '%s' "${dst}"
}

confirm_overwrite() {
    local answer
    if [ "${ASSUME_YES}" = "y" ]; then
        return 0
    fi
    printf '确认将覆盖板载 eMMC 全部内容？输入 yes 继续，其他任意输入取消: '
    read -r answer || die "已取消"
    [ "${answer}" = "yes" ] || die "已取消"
}

cmd_flash() {
    local state src img size space

    has_cmd rkdeveloptool || die "未找到 rkdeveloptool，请先安装:
  sudo apt-get install -y rkdeveloptool"

    src="$(pick_image)"
    if [ -z "${src}" ]; then
        if [ "${VARIANT}" = "std" ]; then
            die "release/ 中没有 std 版镜像，请先运行: ./scripts/haos-k11c.sh build --no-core"
        fi
        die "release/ 中没有 core 版镜像，请先运行: ./scripts/haos-k11c.sh build"
    fi

    state="$(board_state)"
    case "${state}" in
        maskrom)
            ok "板端处于 Maskrom 模式（${MASKROM_VID_PID}）"
            ;;
        loader)
            warn "板端处于 Loader 模式（${LOADER_VID_PID}），将尝试继续"
            ;;
        *)
            die "未检测到 Rockchip 设备（期望 ${MASKROM_VID_PID}）。
请让板子进入 Maskrom 模式：按住 MASKROM / Recovery 键再上电，然后重新运行本命令。"
            ;;
    esac

    space="$(free_gb)"
    if [ -z "${space}" ] || [ "${space}" -lt "${MIN_FREE_GB}" ]; then
        die "可用磁盘空间不足（当前 ${space:-未知} GB，需 ≥ ${MIN_FREE_GB} GB 用于解压镜像）"
    fi

    img="$(ensure_extracted "${src}")"
    size="$(du -h "${img}" | cut -f1)"

    printf '\n将要写入:\n'
    printf '  镜像: %s (%s)\n' "${img#"${REPO_DIR}"/}" "${size}"
    printf '  目标: 板载 eMMC（从 LBA 0 起，全盘覆盖）\n\n'

    confirm_overwrite

    log "载入 loader（${LOADER#"${REPO_DIR}"/}）"
    sudo rkdeveloptool db "${LOADER}"

    log "写入镜像（耗时取决于 USB 速率，请耐心等待）"
    sudo rkdeveloptool wl 0 "${img}"

    log "复位板端"
    sudo rkdeveloptool rd

    log "烧录完成"
    cat >&2 <<'EOF'
板子已复位并从 eMMC 启动，可用串口观察启动过程：

  sudo minicom -D /dev/ttyUSB0 -b 1500000
EOF
}

# --- 检查 ---

cmd_check() {
    local rc=0 state space found

    printf '\n=== 依赖 ===\n'
    if has_cmd docker && docker info >/dev/null 2>&1; then
        ok "docker 可用"
    else
        fail "docker 不可用（构建需要）"
        rc=1
    fi

    if has_cmd rkdeveloptool; then
        ok "rkdeveloptool 已安装"
    else
        fail "rkdeveloptool 未安装（烧录需要）：sudo apt-get install -y rkdeveloptool"
        rc=1
    fi

    printf '\n=== 板端状态 ===\n'
    state="$(board_state)"
    case "${state}" in
        maskrom) ok "Maskrom 模式（${MASKROM_VID_PID}），可以烧录" ;;
        loader)  warn "Loader 模式（${LOADER_VID_PID}），可以尝试烧录" ;;
        *)       fail "未检测到设备（期望 ${MASKROM_VID_PID}）；按住 MASKROM / Recovery 键再上电进入该模式" ;;
    esac

    printf '\n=== release/ 产物 ===\n'
    found=0
    for f in "${REPO_DIR}/${RELEASE_DIR}"/*.img.xz "${REPO_DIR}/${RELEASE_DIR}"/*.raucb; do
        [ -e "${f}" ] || continue
        printf '  %-46s %6s  %s\n' \
            "$(basename "${f}")" \
            "$(du -h "${f}" | cut -f1)" \
            "$(date -r "${f}" '+%m-%d %H:%M')"
        found=1
    done
    if [ "${found}" -eq 0 ]; then
        warn "暂无产物，先运行: ./scripts/haos-k11c.sh build"
    fi

    printf '\n=== 磁盘空间 ===\n'
    space="$(free_gb)"
    if [ -n "${space}" ] && [ "${space}" -ge "${MIN_FREE_GB}" ]; then
        ok "可用 ${space} GB（解压镜像需 ≥ ${MIN_FREE_GB} GB）"
    else
        fail "可用 ${space:-未知} GB，不足 ${MIN_FREE_GB} GB"
        rc=1
    fi

    printf '\n'
    if [ "${rc}" -eq 0 ]; then
        log "检查通过"
    else
        log "存在问题，见上方 [FAIL] 项"
    fi
    return "${rc}"
}

# ── main ──
main() {
    parse_args "$@"

    case "${COMMAND}" in
        build) cmd_build ;;
        flash) cmd_flash ;;
        check) cmd_check ;;
        *)     usage; exit 1 ;;
    esac
}

main "$@"
