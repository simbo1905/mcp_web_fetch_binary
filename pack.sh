#!/usr/bin/env sh
# POSIX-compliant build script for web-fetch-binary-mcp
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="web-fetch-binary-mcp"
DIST_DIR="$SCRIPT_DIR/dist"

echo "Building $APP_NAME with PyInstaller..."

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
    --name "$APP_NAME" \
    --clean \
    --noconfirm \
    src/web_fetch_binary_mcp/server.py

echo ""
echo "Build complete!"
echo "Binary: $DIST_DIR/$APP_NAME"
ls -lh "$DIST_DIR/$APP_NAME"
