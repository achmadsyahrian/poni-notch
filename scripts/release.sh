#!/bin/bash
# Rilis versi baru ke GitHub.
# 1. Naikkan CFBundleShortVersionString di Resources/Info.plist
# 2. Tambahkan bagian "## [x.y.z] - tanggal" di CHANGELOG.md, lalu commit
# 3. Jalankan: ./scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
TAG="v$VERSION"

[ -z "$(git status --porcelain)" ] || { echo "✗ Masih ada perubahan yang belum di-commit."; exit 1; }
git rev-parse "$TAG" >/dev/null 2>&1 && { echo "✗ Tag $TAG sudah ada. Naikkan versi di Info.plist."; exit 1; }
grep -q "^## \[$VERSION\]" CHANGELOG.md || { echo "✗ CHANGELOG.md belum punya bagian [$VERSION]."; exit 1; }

./scripts/build.sh
ZIP="build/Poni-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent build/Poni.app "$ZIP"

# Catatan rilis = bagian versi ini di CHANGELOG + cara pasang.
NOTES=$(mktemp)
awk -v v="$VERSION" '
  $0 ~ "^## \\[" v "\\]" { on = 1; next }
  on && /^## \[/ { exit }
  on && /^\[.*\]: / { next }
  on { print }
' CHANGELOG.md > "$NOTES"
cat >> "$NOTES" <<'EOF'

### Install
1. Download `Poni-*.zip` below, unzip it, and move **Poni.app** to **Applications**.
2. Poni is not notarized, so macOS blocks it on first open. Open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**.
   Or run: `xattr -dr com.apple.quarantine /Applications/Poni.app`
3. Hover over the notch.

Requires a MacBook with a notch on macOS 14 or later (Apple silicon).
You can also build it yourself: `./scripts/build.sh --install`
EOF

git tag -a "$TAG" -m "Poni $VERSION"
git push origin "$TAG"
gh release create "$TAG" "$ZIP" --title "Poni $VERSION" --notes-file "$NOTES"
rm -f "$NOTES"
echo "✓ Rilis $TAG terbit"
