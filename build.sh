#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="Quota Bar.app"
BUNDLE_ID="${BUNDLE_ID:-}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
INSTALL_APP=0
REGEN_ICON=0

for arg in "$@"; do
    case "$arg" in
        --install) INSTALL_APP=1 ;;
        --regenerate-icon) REGEN_ICON=1 ;;
        -h|--help)
            cat <<'EOF'
Usage: ./build.sh [--install] [--regenerate-icon]

Options:
  --install           Copy built app bundle to /Applications/Quota Bar.app
  --regenerate-icon   Re-render Resources/AppIcon.png and Resources/AppIcon.icns

Environment variables:
  BUNDLE_ID           Override CFBundleIdentifier (default: from Resources/Info.plist)
  SIGN_IDENTITY       codesign identity (default: "-" ad-hoc)
EOF
            exit 0
            ;;
        *)
            printf 'Unknown option: %s\n' "$arg" >&2
            exit 1
            ;;
    esac
done

build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT

if [ "$REGEN_ICON" -eq 1 ] || [ ! -f Resources/AppIcon.icns ]; then
    swift scripts/generate-icon.swift Resources/AppIcon.png
    iconset="$build_dir/AppIcon.iconset"
    mkdir -p "$iconset"
    for sz in 16 32 128 256 512; do
        sips -z "$sz" "$sz" Resources/AppIcon.png --out "$iconset/icon_${sz}x${sz}.png" >/dev/null
        sz2=$((sz * 2))
        sips -z "$sz2" "$sz2" Resources/AppIcon.png --out "$iconset/icon_${sz}x${sz}@2x.png" >/dev/null
    done
    iconutil -c icns "$iconset" -o Resources/AppIcon.icns
fi

contents="$build_dir/$APP_NAME/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Resources/Info.plist "$contents/Info.plist"
if [ -n "$BUNDLE_ID" ]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$contents/Info.plist"
fi
cp Resources/AppIcon.icns "$contents/Resources/AppIcon.icns"

for icon in Blossom Gemini Claude; do
    sed -e 's/1em/96/g' "Resources/$icon.svg" > "$build_dir/$icon.svg"
    sips -s format png "$build_dir/$icon.svg" --out "$contents/Resources/$icon.png" >/dev/null
done

sources=(
    Sources/Models.swift
    Sources/Config.swift
    Sources/QuotaCommand.swift
    Sources/StatusIconRenderer.swift
    Sources/Providers/CodexQuotaProvider.swift
    Sources/Providers/ClaudeQuotaProvider.swift
    Sources/Providers/AntigravityQuotaProvider.swift
    Sources/main.swift
)

for arch in arm64 x86_64; do
    xcrun swiftc -swift-version 6 -warnings-as-errors -O -target "$arch-apple-macosx13.0" \
        "${sources[@]}" -o "$build_dir/QuotaBar-$arch"
done
xcrun lipo -create "$build_dir/QuotaBar-arm64" "$build_dir/QuotaBar-x86_64" -output "$contents/MacOS/QuotaBar"

codesign --force --sign "$SIGN_IDENTITY" "$build_dir/$APP_NAME"
codesign --verify --deep --strict "$build_dir/$APP_NAME"

mkdir -p dist
rm -rf "dist/$APP_NAME"
ditto "$build_dir/$APP_NAME" "dist/$APP_NAME"
printf '%s\n' "$PWD/dist/$APP_NAME"

if [ "$INSTALL_APP" -eq 1 ]; then
    rm -rf "/Applications/$APP_NAME"
    ditto "dist/$APP_NAME" "/Applications/$APP_NAME"
    touch "/Applications/$APP_NAME"
    printf 'Installed to /Applications/%s\n' "$APP_NAME"
fi
