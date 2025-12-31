#!/usr/bin/env sh
# POSIX-compliant build script for web-fetch-binary-mcp
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="web-fetch-binary-mcp"
DIST_DIR="$SCRIPT_DIR/dist"

# Detect OS and Arch
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"

# Normalize Arch
case "$ARCH" in
    x86_64|amd64) ARCH="x64" ;;
    aarch64|arm64) ARCH="arm64" ;;
esac

TARGET_NAME="${APP_NAME}-${OS}-${ARCH}"

echo "Building $TARGET_NAME with PyInstaller..."

# Ensure pyinstaller is available
if ! uv run python -c "import PyInstaller" 2>/dev/null; then
    echo "Installing PyInstaller..."
    uv add --dev pyinstaller
fi

# Clean previous builds
rm -rf "$DIST_DIR" build "${APP_NAME}.spec" 2>/dev/null || true

# Run PyInstaller
uv run pyinstaller \
    --onefile \
    --name "$TARGET_NAME" \
    --clean \
    --noconfirm \
    src/web_fetch_binary_mcp/server.py

echo ""
echo "Build complete!"
echo "Binary: $DIST_DIR/$TARGET_NAME"
ls -lh "$DIST_DIR/$TARGET_NAME"
