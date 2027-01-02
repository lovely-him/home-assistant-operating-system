#!/usr/bin/env bash
# 幂等地把 dist/ 下已准备好的产物发布为 GitHub Release。
# 由 .github/workflows/upstream-sync.yaml 的 publish / republish job 调用。
#
# 环境变量:
#   V        版本号（如 19.0）
#   TARGET   板型（如 rk3566_k11c）
#   GH_TOKEN 发布用 token（需 contents: write，用 SYNC_TOKEN；GITHUB_TOKEN 调
#            POST /releases 会收到 HTTP 500）
#
# 前置: 已 checkout 到目标提交（缺 tag 时会打在 HEAD 上），dist/ 下有
#       haos_<target>-<ver>-core.img.xz / -std.img.xz / .raucb / haos-signing-cert.pem
#
# 幂等语义:
#   - tag 已存在: 直接复用（不再因 git tag -a 报错）；仅当它不是 HEAD 的祖先时告警
#   - release 已存在: 更新标题/说明，并用 --clobber 覆盖上传资产
set -euo pipefail

: "${V:?需要环境变量 V（版本号）}"
: "${TARGET:?需要环境变量 TARGET（板型）}"
: "${GH_TOKEN:?需要环境变量 GH_TOKEN}"

TITLE="HAOS ${V} for KICKPI K11C (RK3566)"
NOTES="自动构建发布（已通过构建验证后合并到主分支）。

产物：
- haos_${TARGET}-${V}-core.img.xz（预载 Core，首启免联网）
- haos_${TARGET}-${V}-std.img.xz（不含 Core，首启联网拉取）
- haos_${TARGET}-${V}.raucb（OTA 升级包）
- haos-signing-cert.pem（RAUC 升级签名证书）

烧录：xz -dc <img.xz> | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync"

if git rev-parse -q --verify "refs/tags/${V}" >/dev/null; then
  TAG_COMMIT="$(git rev-list -n1 "${V}")"
  echo "tag ${V} 已存在（$(git rev-parse --short "${TAG_COMMIT}")），跳过创建"
  if ! git merge-base --is-ancestor "${TAG_COMMIT}" HEAD; then
    echo "::warning::tag ${V} 指向 ${TAG_COMMIT}，不是当前 HEAD 的祖先"
  fi
else
  git tag -a "${V}" -m "${TITLE}"
  git push origin "${V}"
  echo "已创建并推送 tag ${V}"
fi

if gh release view "${V}" >/dev/null 2>&1; then
  echo "Release ${V} 已存在，更新标题/说明并覆盖上传资产"
  gh release edit "${V}" --title "${TITLE}" --notes "${NOTES}"
  gh release upload "${V}" dist/* --clobber
else
  echo "创建 Release ${V} 并上传资产"
  gh release create "${V}" dist/* --title "${TITLE}" --notes "${NOTES}"
fi

echo "发布完成: $(gh release view "${V}" --json url --jq .url)"
