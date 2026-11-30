#!/bin/zsh
# Builds Swarmfall.app and packages it for a GitHub release:
#   dist/Swarmfall-v<version>-macOS-arm64.dmg, .zip and SHA256SUMS.txt
# Usage: ./package_release.sh 1.0
set -euo pipefail

cd "$(dirname "$0")"
VERSION="${1:-1.0}"
NAME="Swarmfall-v${VERSION}-macOS-arm64"

./bundle_app.sh

rm -rf dist
mkdir -p dist

# Zip (keeps the code signature and bundle structure intact)
ditto -c -k --norsrc --keepParent "Swarmfall.app" "dist/${NAME}.zip"

# Disk image with a drag-to-Applications layout
STAGE="$(mktemp -d)"
ditto --norsrc --noextattr "Swarmfall.app" "$STAGE/Swarmfall.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Swarmfall ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "dist/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd dist && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > SHA256SUMS.txt)
ls -l dist
cat dist/SHA256SUMS.txt
