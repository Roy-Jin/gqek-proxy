#!/usr/bin/env bash
# Generates the GitHub release body: categorized changes plus install info.
# Usage: release-notes.sh <tag> [owner/repo]
set -euo pipefail

TAG="${1:?tag required}"
REPO="${2:-${GITHUB_REPOSITORY:-}}"
MAX_ITEMS=60

# Previous tag reachable from the parent of this tag; empty on the first release.
PREV_TAG="$(git describe --tags --abbrev=0 "${TAG}^" 2>/dev/null || true)"
if [ -n "$PREV_TAG" ]; then
  RANGE="${PREV_TAG}..${TAG}"
else
  RANGE="${TAG}"
fi

mapfile -t SUBJECTS < <(git log "${RANGE}" --no-merges --pretty=format:'%s')
TOTAL="${#SUBJECTS[@]}"
TRUNCATED=0
if [ "$TOTAL" -gt "$MAX_ITEMS" ]; then
  TRUNCATED=$((TOTAL - MAX_ITEMS))
  SUBJECTS=("${SUBJECTS[@]:0:$MAX_ITEMS}")
fi

FEAT=()
FIX=()
OTHER=()

# Regexes live in variables: bash's [[ =~ ]] lexer misparses literal parens inline.
RE_FEAT='^(feat|feature)(\([^)]*\))?!?:[[:space:]]*(.+)$'
RE_FIX='^(fix|bugfix|hotfix)(\([^)]*\))?!?:[[:space:]]*(.+)$'
RE_ANY='^[a-zA-Z]+(\([^)]*\))?!?:[[:space:]]*(.+)$'

for SUBJECT in ${SUBJECTS[@]+"${SUBJECTS[@]}"}; do
  if [ -z "$SUBJECT" ]; then continue; fi
  case "$SUBJECT" in
    Merge\ *) continue ;;
  esac
  if [[ "$SUBJECT" =~ $RE_FEAT ]]; then
    FEAT+=("${BASH_REMATCH[3]}")
  elif [[ "$SUBJECT" =~ $RE_FIX ]]; then
    FIX+=("${BASH_REMATCH[3]}")
  elif [[ "$SUBJECT" =~ $RE_ANY ]]; then
    OTHER+=("${BASH_REMATCH[2]}")
  else
    OTHER+=("$SUBJECT")
  fi
done

print_section() {
  local title="$1"
  shift
  printf '### %s\n\n' "$title"
  local item
  for item in "$@"; do
    printf -- '- %s\n' "$item"
  done
  printf '\n'
}

printf '## 本次更新\n\n'
if [ "${#FEAT[@]}" -eq 0 ] && [ "${#FIX[@]}" -eq 0 ] && [ "${#OTHER[@]}" -eq 0 ]; then
  printf -- '- 本次发布以细节优化与稳定性改进为主。\n\n'
fi
if [ "${#FEAT[@]}" -gt 0 ]; then print_section "新增功能" "${FEAT[@]}"; fi
if [ "${#FIX[@]}" -gt 0 ]; then print_section "问题修复" "${FIX[@]}"; fi
if [ "${#OTHER[@]}" -gt 0 ]; then print_section "其他改进" "${OTHER[@]}"; fi
if [ "$TRUNCATED" -gt 0 ]; then
  printf '> 另有 %d 条提交未列出，见下方完整变更记录。\n\n' "$TRUNCATED"
fi

cat <<'TABLE'
## 安装包

| 架构 | 文件 | 适用设备 |
| --- | --- | --- |
| arm64-v8a | `gqek-proxy-arm64-v8a.apk` | 绝大多数安卓手机 |
| armeabi-v7a | `gqek-proxy-armeabi-v7a.apk` | 较老的 32 位设备 |
| x86_64 | `gqek-proxy-x86_64.apk` | 模拟器 |
| universal | `gqek-proxy-universal.apk` | 不确定时选这个 |
| Windows x64 | `gqek-proxy-windows-x64-setup.exe` | Windows 10/11 电脑 |

App 内「立即更新」会自动匹配当前设备（安卓按 CPU 架构，Windows 自动下载安装包），无需手动选择；也可以在「更新选项」里手动检查。

安装包完整性可通过 `SHA256SUMS.txt` 校验。

---

TABLE

if [ -n "$REPO" ] && [ -n "$PREV_TAG" ]; then
  printf '**完整变更记录**：[%s...%s](https://github.com/%s/compare/%s...%s)\n' \
    "$PREV_TAG" "$TAG" "$REPO" "$PREV_TAG" "$TAG"
elif [ -n "$REPO" ]; then
  printf '**完整变更记录**：[%s](https://github.com/%s/commits/%s)\n' \
    "$TAG" "$REPO" "$TAG"
fi
