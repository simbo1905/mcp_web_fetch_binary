# Windows PowerShell build script for web-fetch-binary-mcp
$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
Set-Location $ScriptDir

$AppName = "web-fetch-binary-mcp"
$DistDir = Join-Path $ScriptDir "dist"

# Detect Architecture
if ($env:PROCESSOR_ARCHITECTURE -eq "AMD64") {
    $Arch = "x64"
} elseif ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") {
    $Arch = "arm64"
} else {
    $Arch = "x86"
}

$TargetName = "${AppName}-windows-${Arch}"

Write-Host "Building $TargetName with PyInstaller..."

# Ensure pyinstaller is available
try {
    uv run python -c "import PyInstaller" 2>$null
} catch {
    Write-Host "Installing PyInstaller..."
    uv add --dev pyinstaller
}

# Clean previous builds
if (Test-Path $DistDir) { Remove-Item -Recurse -Force $DistDir }
if (Test-Path "build") { Remove-Item -Recurse -Force "build" }
if (Test-Path "$AppName.spec") { Remove-Item -Force "$AppName.spec" }
if (Test-Path "$TargetName.spec") { Remove-Item -Force "$TargetName.spec" }

# Run PyInstaller
# Note: On Windows, pyinstaller creates .exe
uv run pyinstaller `
    --onefile `
    --name "$TargetName" `
    --clean `
    --noconfirm `
    src/web_fetch_binary_mcp/server.py

Write-Host ""
Write-Host "Build complete!"
Write-Host "Binary: $DistDir\$TargetName.exe"
if (Test-Path "$DistDir\$TargetName.exe") {
    Get-Item "$DistDir\$TargetName.exe"
} else {
    Write-Error "Build failed or binary not found at expected location."
}
