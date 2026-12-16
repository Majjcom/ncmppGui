#!/usr/bin/env bash
# macOS 构建与打包脚本
# 依赖：Homebrew 安装的 qt@5 与 OpenSSL（openssl@3 / openssl）
# 用法：bash macos/build.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build-macos}"

# 查找 qmake（优先使用 Homebrew qt@5）
QT_PREFIX="${QT_PREFIX:-}"
if [ -z "$QT_PREFIX" ]; then
    if command -v brew >/dev/null 2>&1; then
        QT_PREFIX="$(brew --prefix qt@5 2>/dev/null || true)"
    fi
fi
if [ -z "$QT_PREFIX" ] || [ ! -x "$QT_PREFIX/bin/qmake" ]; then
    for candidate in /opt/homebrew/opt/qt@5 /usr/local/opt/qt@5; do
        if [ -x "$candidate/bin/qmake" ]; then
            QT_PREFIX="$candidate"
            break
        fi
    done
fi
if [ -z "$QT_PREFIX" ] || [ ! -x "$QT_PREFIX/bin/qmake" ]; then
    echo "未找到 qmake，请先执行：brew install qt@5" >&2
    exit 1
fi

mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

# sdk_no_version_check 用于屏蔽新版 macOS SDK 触发的 Qt 5 警告
"$QT_PREFIX/bin/qmake" "$ROOT_DIR/ncmppGui/ncmppGui.pro" CONFIG+=sdk_no_version_check
# qmake 生成的 Makefile 不跟踪自定义 Info.plist 的变更，主动删除以强制重新生成
rm -f "$BUILD_DIR/ncmppGui.app/Contents/Info.plist"
make -j"$(sysctl -n hw.ncpu)"

APP_PATH="$BUILD_DIR/ncmppGui.app"
if [ ! -d "$APP_PATH" ]; then
    echo "构建失败：未找到 $APP_PATH" >&2
    exit 1
fi

# 打包 Qt 依赖
"$QT_PREFIX/bin/macdeployqt" "$APP_PATH"

FRAMEWORKS_DIR="$APP_PATH/Contents/Frameworks"

# 将动态链接的 OpenSSL 库一并打包，使 .app 可脱离 Homebrew 运行
CRYPTO_LIB="$(otool -L "$APP_PATH/Contents/MacOS/ncmppGui" | awk '/libcrypto/ {print $1; exit}')"
if [ -n "${CRYPTO_LIB:-}" ] && [ -f "$CRYPTO_LIB" ]; then
    CRYPTO_NAME="$(basename "$CRYPTO_LIB")"
    cp -L "$CRYPTO_LIB" "$FRAMEWORKS_DIR/$CRYPTO_NAME"
    chmod u+w "$FRAMEWORKS_DIR/$CRYPTO_NAME"
    install_name_tool -change "$CRYPTO_LIB" "@executable_path/../Frameworks/$CRYPTO_NAME" \
        "$APP_PATH/Contents/MacOS/ncmppGui"
fi

# macdeployqt 可能漏掉部分 Homebrew 库的 @rpath 传递依赖（如 libbrotlicommon、libsharpyuv），
# 这里递归补齐并改写为包内路径
HOMEBREW_LIB_DIRS=()
for dir in /opt/homebrew/lib /usr/local/lib; do
    [ -d "$dir" ] && HOMEBREW_LIB_DIRS+=("$dir")
done
for dir in /opt/homebrew/opt/*/lib /usr/local/opt/*/lib; do
    [ -d "$dir" ] && HOMEBREW_LIB_DIRS+=("$dir")
done

changed=1
while [ "$changed" -eq 1 ]; do
    changed=0
    while IFS= read -r -d '' bin; do
        while IFS= read -r dep; do
            case "$dep" in
                @rpath/*)
                    name="${dep#@rpath/}"
                    if [ ! -e "$FRAMEWORKS_DIR/$name" ]; then
                        for dir in "${HOMEBREW_LIB_DIRS[@]}"; do
                            if [ -f "$dir/$name" ]; then
                                cp -L "$dir/$name" "$FRAMEWORKS_DIR/$name"
                                chmod u+w "$FRAMEWORKS_DIR/$name" "$bin"
                                install_name_tool -change "$dep" \
                                    "@executable_path/../Frameworks/$name" "$bin"
                                changed=1
                                break
                            fi
                        done
                    fi
                    ;;
            esac
        done < <(otool -L "$bin" 2>/dev/null | tail -n +2 | awk 'NF>=1 {print $1}')
    done < <(find "$APP_PATH/Contents/Frameworks" "$APP_PATH/Contents/PlugIns" "$APP_PATH/Contents/MacOS" \
        -type f \( -perm -111 -o -name '*.dylib' \) -print0)
done

# 清理扩展属性并使用 ad-hoc 签名（arm64 上修改二进制后需要重新签名）
if ! (xattr -cr "$APP_PATH" && codesign --force --deep --sign - "$APP_PATH" 2>/dev/null); then
    # 某些同步目录（如 iCloud 桌面）会自动给 bundle 重新附加 FinderInfo 导致签名失败，
    # 改在临时目录签名后再拷贝回来
    echo "直接签名失败，改在临时目录完成签名..." >&2
    STAGE_DIR="$(mktemp -d)"
    ditto "$APP_PATH" "$STAGE_DIR/ncmppGui.app"
    xattr -cr "$STAGE_DIR/ncmppGui.app"
    codesign --force --deep --sign - "$STAGE_DIR/ncmppGui.app"
    rm -rf "$APP_PATH"
    ditto "$STAGE_DIR/ncmppGui.app" "$APP_PATH"
    rm -rf "$STAGE_DIR"
fi

echo "构建完成：$APP_PATH"
