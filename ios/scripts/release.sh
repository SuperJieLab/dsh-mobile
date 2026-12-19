#!/usr/bin/env bash
#
# 打一个可复现的 iOS Release：版本号来自 iOS 自己的 tag（或非 git 副本的显式参数），dSYM 必须跟包一起留下。
#
# 用法：
#   ios/scripts/release.sh                               归档，校验 dSYM，不导出 ipa（完整 git 仓库，HEAD 需有唯一 ios-vX.Y.Z）
#   ios/scripts/release.sh --ipa                         再加一步导出 ipa（要签名配置齐全）
#   ios/scripts/release.sh --version X.Y.Z --build N [--ipa]
#                                                        脱离 git 的纯 ios 副本：必须显式同时给版本与 build 号
#
# 为什么版本号必须来自 ios-v* tag，而不是从 pbxproj 读：
#   归档的产物回答一个问题 —— **这个包是哪份代码**。pbxproj 里的数字是人手改的，
#   它与 commit 之间没有任何约束；而 tag 指向一个具体的 commit。所以「没有 ios-v* tag 就
#   拒绝归档」不是严格，是这件事的定义。完整仓库不接受 --version/--build，避免绕过 tag。
#
# 为什么 dSYM 要校验 UUID：
#   Release 的符号不在二进制里（`dwarf-with-dsym`），它在独立的 dSYM 文件里。而
#   **UUID 不匹配的 dSYM 一样能打开、一样有内容**，只是解出来的行号是错的 —— 那比
#   没有 dSYM 更坏，因为你会相信它。
#
# build 号只随 iOS 自己的变更递增：git 完整仓库里取「触及 ios/ 路径的提交数」，
# 只有网关目录提交时它不变。

set -uo pipefail

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$IOS_ROOT/build"
ARCHIVE="$OUT/DshMobile.xcarchive"
EXPORT_IPA=0
EXPLICIT_VERSION=""
EXPLICIT_BUILD=""

say() { printf '%s\n' "$*"; }
die() { printf '❌ %s\n' "$*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ipa) EXPORT_IPA=1; shift ;;
    --version)
      [[ $# -ge 2 ]] || die "--version 需要一个值（x.y.z）"
      EXPLICIT_VERSION="$2"; shift 2 ;;
    --build)
      [[ $# -ge 2 ]] || die "--build 需要一个值（正整数）"
      EXPLICIT_BUILD="$2"; shift 2 ;;
    *) die "不认识的参数：$1（只有 --ipa、--version、--build）" ;;
  esac
done

IN_GIT=0
if git -C "$IOS_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  IN_GIT=1
fi

TAG=""
VERSION=""
BUILD=""
COMMIT="-"

if [[ $IN_GIT -eq 1 ]]; then
  # 完整 git 仓库里版本只来自 ios-vX.Y.Z tag，显式参数不得绕过它。
  if [[ -n "$EXPLICIT_VERSION" || -n "$EXPLICIT_BUILD" ]]; then
    die "完整 git 仓库的归档版本只来自 ios-vX.Y.Z tag，不接受 --version / --build（它们只用于脱离 git 的纯 ios 副本）"
  fi
  # 只要求 ios 子树干净；根仓库其它目录（如网关）的未提交改动不阻止 iOS 归档。
  DIRTY=$(cd "$IOS_ROOT" && git status --porcelain --untracked-files=no -- .)
  if [[ -n "$DIRTY" ]]; then
    say "ios/ 子树有未提交的改动："
    printf '%s\n' "$DIRTY"
    die "先提交（或 stash）再归档 —— 否则这个包对不上任何 commit"
  fi
  # 只认 HEAD 上的 ios-v* 标签；同一 commit 上的 gateway-v* 不在列表里，不影响。
  TAGS="$(git -C "$IOS_ROOT" tag --points-at HEAD --list 'ios-v*')"
  COUNT="$(printf '%s\n' "$TAGS" | sed '/^$/d' | wc -l | tr -d ' ')"
  if [[ "$COUNT" -eq 0 ]]; then
    die "HEAD 上没有 ios-vX.Y.Z tag。发布 iOS 需要打一个：
     git tag -a ios-v0.1.0 -m \"$(git log -1 --format=%s)\"
     然后重跑本脚本"
  fi
  if [[ "$COUNT" -gt 1 ]]; then
    say "HEAD 上有多个 ios-v* tag："
    printf '%s\n' "$TAGS"
    die "一个 commit 只能对应一个 iOS 版本 tag —— 先删掉多余的再归档"
  fi
  TAG="$TAGS"
  VERSION="${TAG#ios-v}"
  # 只接受 x.y.z：CFBundleShortVersionString 就是这个形状，带后缀（-beta、-5-gabc）会被拒。
  if ! printf '%s' "$VERSION" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    die "tag「${TAG}」不是 ios-vX.Y.Z 形状（CFBundleShortVersionString 不接受后缀）"
  fi
  # CFBundleVersion 必须单调递增且唯一；只数触及 ios/ 的提交，网关提交不让它跳变。
  BUILD="$(git -C "$IOS_ROOT" rev-list --count HEAD -- .)"
  if ! printf '%s' "$BUILD" | grep -qE '^[1-9][0-9]*$'; then
    die "算不出正的 build 号（触及 ios/ 的提交数：${BUILD:-<空>}）"
  fi
  COMMIT="$(git -C "$IOS_ROOT" rev-parse --short HEAD)"
else
  # 脱离 git 的纯 ios 副本：没有 tag 可查，调用方必须同时给出两个显式参数。
  if [[ -z "$EXPLICIT_VERSION" || -z "$EXPLICIT_BUILD" ]]; then
    die "不在 git 工作树内：归档必须同时提供 --version X.Y.Z 与 --build N"
  fi
  VERSION="$EXPLICIT_VERSION"
  BUILD="$EXPLICIT_BUILD"
  if ! printf '%s' "$VERSION" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    die "--version「${VERSION}」不是 x.y.z 形状（CFBundleShortVersionString 不接受后缀）"
  fi
  if ! printf '%s' "$BUILD" | grep -qE '^[1-9][0-9]*$'; then
    die "--build「${BUILD}」必须是正整数（CFBundleVersion）"
  fi
fi

say "版本 ${VERSION}（build ${BUILD}）· commit ${COMMIT}${TAG:+ · tag $TAG}"

# ── 归档 ────────────────────────────────────────────────────────────────────
mkdir -p "$OUT"
rm -rf "$ARCHIVE"

# 本机沙箱（WorkBuddy 的 Bash）要关掉 Swift 宏插件沙箱；CI / 用户终端不需要。
EXTRA=()
if [[ -z "${CI:-}" ]]; then
  EXTRA=(OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox')
fi

say "归档中…"
xcodebuild archive \
  -project "$IOS_ROOT/DshMobile.xcodeproj" \
  -scheme DshMobile \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD" \
  ${EXTRA[@]+"${EXTRA[@]}"} > "$OUT/archive.log" 2>&1

if [[ ! -d "$ARCHIVE" ]]; then
  say "归档失败，错误："
  grep -E 'error:|The following build commands failed' "$OUT/archive.log" | head -20
  die "完整日志：${OUT#"$IOS_ROOT"/}/archive.log"
fi

# ── dSYM：必须存在，且 UUID 与二进制一致 ────────────────────────────────────
DSYM="$ARCHIVE/dSYMs/DshMobile.app.dSYM"
APP="$ARCHIVE/Products/Applications/DshMobile.app"
BIN="$APP/DshMobile"

[[ -d "$DSYM" ]] || die "归档里没有 dSYM —— Release 的符号就永远丢了，这个包不能发"
[[ -f "$BIN" ]] || die "归档里没有可执行文件（路径变了？）：$BIN"

BIN_UUID=$(dwarfdump --uuid "$BIN" 2>/dev/null | sed -E 's/.*UUID: ([0-9A-F-]+).*/\1/' | head -1)
DSYM_UUID=$(dwarfdump --uuid "$DSYM" 2>/dev/null | sed -E 's/.*UUID: ([0-9A-F-]+).*/\1/' | head -1)

if [[ -z "$BIN_UUID" || "$BIN_UUID" != "$DSYM_UUID" ]]; then
  say "二进制 UUID：${BIN_UUID:-<取不到>}"
  say "dSYM   UUID：${DSYM_UUID:-<取不到>}"
  die "UUID 不一致 —— 这份 dSYM 解不出正确的行号（比没有更坏，因为你会相信它）"
fi

# 体积与符号数：一个只有几千字节的 dSYM 通常意味着符号被剥掉了。
DSYM_SIZE=$(du -sh "$DSYM" | cut -f1)

# ── 可选：导出 ipa ──────────────────────────────────────────────────────────
IPA_NOTE="未导出（--ipa 才会导出）"
if [[ $EXPORT_IPA -eq 1 ]]; then
  PLIST="$OUT/exportOptions.plist"
  # method=development：免费 Apple ID / 开发证书那条路。Ad Hoc 与 App Store 都要付费账号。
  cat > "$PLIST" <<'PLIST_EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>development</string>
  <key>signingStyle</key><string>automatic</string>
  <key>stripSwiftSymbols</key><true/>
  <key>compileBitcode</key><false/>
</dict>
</plist>
PLIST_EOF

  say "导出 ipa…"
  if xcodebuild -exportArchive -archivePath "$ARCHIVE" \
       -exportOptionsPlist "$PLIST" -exportPath "$OUT/ipa" \
       -allowProvisioningUpdates > "$OUT/export.log" 2>&1; then
    IPA_NOTE="$(ls "$OUT/ipa"/*.ipa 2>/dev/null | head -1)"
    [[ -n "$IPA_NOTE" ]] || IPA_NOTE="导出成功但没找到 .ipa（见 ${OUT#"$IOS_ROOT"/}/export.log）"
  else
    # 导出失败不算整体失败：归档与 dSYM 已经到手，那才是这次要的东西。
    say "⚠️ ipa 导出失败（归档与 dSYM 仍然有效）："
    grep -E 'error:' "$OUT/export.log" | head -5
    IPA_NOTE="导出失败（见 ${OUT#"$IOS_ROOT"/}/export.log）"
  fi
fi

# ── 结论 ────────────────────────────────────────────────────────────────────
say ""
say "────────────────────────────────────────────"
say "版本        ${VERSION} (${BUILD})"
say "commit      ${COMMIT}"
say "归档        ${ARCHIVE#"$IOS_ROOT"/}"
say "dSYM        ${DSYM#"$IOS_ROOT"/}  (${DSYM_SIZE})"
say "UUID        ${BIN_UUID}"
say "ipa         ${IPA_NOTE}"
say "────────────────────────────────────────────"
say ""
say "符号化一条崩溃栈："
say "  atos -o \"${DSYM#"$IOS_ROOT"/}/Contents/Resources/DWARF/DshMobile\" -arch arm64 -l <load address> <address>"
say ""
say "把 dSYM 与 ipa 一起归档（或上传到崩溃服务）—— 丢了 dSYM，这个包的崩溃栈就永远解不出。"
