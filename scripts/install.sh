#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Stick Desk"
BIN_NAME="StickDesk"
APP_SRC="${ROOT}/dist/${APP_NAME}.app"
APP_DST="${HOME}/Applications/${APP_NAME}.app"

echo "=== Stick Desk installer ==="
mkdir -p "${HOME}/Applications" "${ROOT}/dist" "${ROOT}/assets"

echo "=== App icon ==="
PNG="${ROOT}/assets/AppIcon.png"
ICONSET="${ROOT}/assets/AppIcon.iconset"
ICNS="${ROOT}/assets/AppIcon.icns"
if python3 "${ROOT}/tools/make_icon.py"; then
  rm -rf "${ICONSET}"
  mkdir -p "${ICONSET}"
  sips -z 16 16     "${PNG}" --out "${ICONSET}/icon_16x16.png" >/dev/null
  sips -z 32 32     "${PNG}" --out "${ICONSET}/icon_16x16@2x.png" >/dev/null
  sips -z 32 32     "${PNG}" --out "${ICONSET}/icon_32x32.png" >/dev/null
  sips -z 64 64     "${PNG}" --out "${ICONSET}/icon_32x32@2x.png" >/dev/null
  sips -z 128 128   "${PNG}" --out "${ICONSET}/icon_128x128.png" >/dev/null
  sips -z 256 256   "${PNG}" --out "${ICONSET}/icon_128x128@2x.png" >/dev/null
  sips -z 256 256   "${PNG}" --out "${ICONSET}/icon_256x256.png" >/dev/null
  sips -z 512 512   "${PNG}" --out "${ICONSET}/icon_256x256@2x.png" >/dev/null
  sips -z 512 512   "${PNG}" --out "${ICONSET}/icon_512x512.png" >/dev/null
  sips -z 1024 1024 "${PNG}" --out "${ICONSET}/icon_512x512@2x.png" >/dev/null
  iconutil -c icns "${ICONSET}" -o "${ICNS}"
  rm -rf "${ICONSET}"
fi

echo "=== Compile ==="
cd "${ROOT}"
swift build --arch arm64
BIN="$(swift build --arch arm64 --show-bin-path)/${BIN_NAME}"
if [[ ! -x "${BIN}" ]]; then
  echo "build failed: missing ${BIN}" >&2
  exit 1
fi

echo "=== App bundle ==="
rm -rf "${APP_SRC}"
mkdir -p "${APP_SRC}/Contents/MacOS" "${APP_SRC}/Contents/Resources"
cp "${ROOT}/native/Info.plist" "${APP_SRC}/Contents/Info.plist"
cp "${BIN}" "${APP_SRC}/Contents/MacOS/${BIN_NAME}"
chmod +x "${APP_SRC}/Contents/MacOS/${BIN_NAME}"
if [[ -f "${ICNS}" ]]; then
  cp "${ICNS}" "${APP_SRC}/Contents/Resources/AppIcon.icns"
fi
echo -n "APPL????" > "${APP_SRC}/Contents/PkgInfo"
codesign --force --sign - --deep "${APP_SRC}" >/dev/null
xattr -dr com.apple.quarantine "${APP_SRC}" 2>/dev/null || true

rm -rf "${APP_DST}"
ditto "${APP_SRC}" "${APP_DST}"
xattr -dr com.apple.quarantine "${APP_DST}" 2>/dev/null || true

if [[ -x "${HOME}/GameStudio/tools/add-to-dock.sh" ]]; then
  zsh "${HOME}/GameStudio/tools/add-to-dock.sh" "${APP_DST}" || true
fi

echo "Installed ${APP_DST}"
