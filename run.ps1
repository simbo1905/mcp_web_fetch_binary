# Windows PowerShell run script for web-fetch-binary-mcp
param (
    [string]$Command,
    [string]$AllowedFolders,
    [string]$SseHost = "127.0.0.1",
    [string]$SsePort = "8000",
    [string]$LogsDir = ".tmp",
    [switch]$Debug
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
Set-Location $ScriptDir

# Resolve LogsDir
if (-not (Test-Path $LogsDir)) {
    New-Item -ItemType Directory -Force -Path $LogsDir | Out-Null
}
$LogsDir = Resolve-Path $LogsDir
$PidFile = Join-Path $LogsDir "server.pid"
$LogFile = Join-Path $LogsDir "server.log"

# Detect Architecture to find binary
if ($env:PROCESSOR_ARCHITECTURE -eq "AMD64") {
    $Arch = "x64"
} elseif ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") {
    $Arch = "arm64"
} else {
    $Arch = "x86"
}
$BinaryName = "web-fetch-binary-mcp-windows-${Arch}.exe"
$Binary = Join-Path $ScriptDir "dist\$BinaryName"

function Get-ServerProcess {
    if (Test-Path $PidFile) {
        $pidVal = Get-Content $PidFile
        try {
            return Get-Process -Id $pidVal -ErrorAction Stop
        } catch {
            return $null
        }
    }
    return $null
}

function Start-Server {
    if (-not $AllowedFolders) {
        Write-Error "-AllowedFolders is required"
        exit 1
    }

    $proc = Get-ServerProcess
    if ($proc) {
        Write-Host "Server already running (PID: $($proc.Id))"
        exit 1
    }

    $argsList = @("--allowed-folders", $AllowedFolders, "--sse", "--sse-host", $SseHost, "--sse-port", $SsePort)
    
    if ($Debug) {
        Write-Host "Starting server in DEBUG mode (uv run)..."
        # Use Start-Process with -WindowStyle Hidden to run in background
        $process = Start-Process -FilePath "uv" -ArgumentList ( @("run", "web-fetch-binary-mcp") + $argsList) -RedirectStandardError $LogFile -PassThru -WindowStyle Hidden
    } else {
        if (-not (Test-Path $Binary)) {
            Write-Error "Binary not found at $Binary. Run .\pack.ps1 first or use -Debug"
            exit 1
        }
        Write-Host "Starting server..."
        $process = Start-Process -FilePath $Binary -ArgumentList $argsList -RedirectStandardError $LogFile -PassThru -WindowStyle Hidden
    }

    $process.Id | Set-Content $PidFile
    Start-Sleep -Seconds 2

    $proc = Get-ServerProcess
    if ($proc) {
        Write-Host "Server started (PID: $($proc.Id))"
        Write-Host "SSE endpoint: http://$SseHost`:$SsePort/sse"
        Write-Host "Logs: $LogFile"
    } else {
        Write-Host "Failed to start server. Check logs:"
        Get-Content $LogFile -Tail 10
        exit 1
    }
}

function Stop-Server {
    $proc = Get-ServerProcess
    if (-not $proc) {
        Write-Host "Server not running"
        if (Test-Path $PidFile) { Remove-Item $PidFile }
        return
    }

    Write-Host "Stopping server (PID: $($proc.Id))..."
    Stop-Process -Id $proc.Id -Force
    Remove-Item $PidFile
    Write-Host "Server stopped"
}

function Get-Status {
    $proc = Get-ServerProcess
    if ($proc) {
        Write-Host "Server is running (PID: $($proc.Id))"
        Write-Host "Logs: $LogFile"
        Write-Host ""
        # Show last few log lines
        Get-Content $LogFile -Tail 2
    } else {
        Write-Host "Server is not running"
        if (Test-Path $PidFile) { Remove-Item $PidFile }
    }
}

# Main Dispatch
switch ($Command) {
    "start" { Start-Server }
    "stop" { Stop-Server }
    "restart" { Stop-Server; Start-Server }
    "status" { Get-Status }
    Default {
        Write-Host "Usage: .\run.ps1 {start|stop|status|restart} -AllowedFolders <paths> [options]"
        Write-Host ""
        Write-Host "Commands:"
        Write-Host "  start   - Start the server"
        Write-Host "  stop    - Stop the server"
        Write-Host "  status  - Check status"
        Write-Host "  restart - Restart the server"
        Write-Host ""
        Write-Host "Options:"
        Write-Host "  -AllowedFolders <string>  Comma-separated list of allowed directories"
        Write-Host "  -SseHost <string>         Host (default: 127.0.0.1)"
        Write-Host "  -SsePort <string>         Port (default: 8000)"
        Write-Host "  -LogsDir <string>         Logs directory (default: .tmp)"
        Write-Host "  -Debug                    Use 'uv run'"
    }
}
