#!/usr/bin/env sh
# POSIX-compliant run script for web-fetch-binary-mcp with pid management
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

# Detect OS and Arch to find binary
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"
case "$ARCH" in
    x86_64|amd64) ARCH="x64" ;;
    aarch64|arm64) ARCH="arm64" ;;
esac

BINARY_NAME="web-fetch-binary-mcp-${OS}-${ARCH}"
BINARY="$SCRIPT_DIR/dist/$BINARY_NAME"

usage() {
    echo "Usage: $0 {start|stop|status|restart} [OPTIONS]"
    echo ""
    echo "Commands:"
    echo "  start   - Start the server in background"
    echo "  stop    - Stop the running server"
    echo "  status  - Check if server is running"
    echo "  restart - Restart the server"
    echo ""
    echo "Options (for start/restart):"
    echo "  --allowed-folders  Comma-separated list of allowed directories (required)"
    echo "  --sse-host         Host for SSE transport (default: 127.0.0.1)"
    echo "  --sse-port         Port for SSE transport (default: 8000)"
    echo "  --logs-dir         Directory for logs and pid file (default: ./.tmp)"
    echo "  --debug            Use 'uv run' instead of binary (for development)"
    exit 1
}

ensure_logs_dir() {
    if ! mkdir -p "$LOGS_DIR" 2>/dev/null; then
        echo "Error: Cannot create logs directory: $LOGS_DIR"
        exit 1
    fi
    if [ ! -w "$LOGS_DIR" ]; then
        echo "Error: Logs directory not writable: $LOGS_DIR"
        exit 1
    fi
}

is_running() {
    if [ -f "$PID_FILE" ]; then
        pid=$(cat "$PID_FILE")
        if kill -0 "$pid" 2>/dev/null; then
            return 0
        fi
    fi
    return 1
}

do_start() {
    # Parse arguments first to get LOGS_DIR
    ALLOWED_FOLDERS=""
    SSE_HOST="127.0.0.1"
    SSE_PORT="8000"
    LOGS_DIR="$SCRIPT_DIR/.tmp"
    DEBUG_MODE=0

    while [ $# -gt 0 ]; do
        case "$1" in
            --allowed-folders)
                ALLOWED_FOLDERS="$2"
                shift 2
                ;;
            --sse-host)
                SSE_HOST="$2"
                shift 2
                ;;
            --sse-port)
                SSE_PORT="$2"
                shift 2
                ;;
            --logs-dir)
                LOGS_DIR="$2"
                shift 2
                ;;
            --debug)
                DEBUG_MODE=1
                shift
                ;;
            *)
                shift
                ;;
        esac
    done

    # Set file paths after parsing
    PID_FILE="$LOGS_DIR/server.pid"
    LOG_FILE="$LOGS_DIR/server.log"

    ensure_logs_dir

    if is_running; then
        echo "Server already running (PID: $(cat "$PID_FILE"))"
        exit 1
    fi

    if [ -z "$ALLOWED_FOLDERS" ]; then
        echo "Error: --allowed-folders is required"
        exit 1
    fi

    if [ "$DEBUG_MODE" -eq 1 ]; then
        if ! command -v uv >/dev/null 2>&1; then
            echo "Error: 'uv' not found on PATH (required for --debug mode)"
            exit 1
        fi
        echo "Starting server in DEBUG mode (uv run)..."
        uv run web-fetch-binary-mcp --allowed-folders "$ALLOWED_FOLDERS" --sse --sse-host "$SSE_HOST" --sse-port "$SSE_PORT" 2>> "$LOG_FILE" &
    else
        if [ ! -x "$BINARY" ]; then
            echo "Error: Binary not found at $BINARY"
            echo "Run ./pack.sh first to build the binary, or use --debug for uv run"
            exit 1
        fi
        echo "Starting server..."
        "$BINARY" --allowed-folders "$ALLOWED_FOLDERS" --sse --sse-host "$SSE_HOST" --sse-port "$SSE_PORT" 2>> "$LOG_FILE" &
    fi

    echo $! > "$PID_FILE"
    sleep 2

    if is_running; then
        echo "Server started (PID: $(cat "$PID_FILE"))"
        echo "SSE endpoint: http://$SSE_HOST:$SSE_PORT/sse"
        echo "Logs: $LOG_FILE"
    else
        echo "Failed to start server. Check logs:"
        cat "$LOG_FILE"
        exit 1
    fi
}

do_stop() {
    # Parse --logs-dir
    LOGS_DIR="$SCRIPT_DIR/.tmp"
    while [ $# -gt 0 ]; do
        case "$1" in
            --logs-dir)
                LOGS_DIR="$2"
                shift 2
                ;;
            *)
                shift
                ;;
        esac
    done
    PID_FILE="$LOGS_DIR/server.pid"
    LOG_FILE="$LOGS_DIR/server.log"

    if ! is_running; then
        echo "Server not running"
        rm -f "$PID_FILE"
        return 0
    fi

    pid=$(cat "$PID_FILE")
    echo "Stopping server (PID: $pid)..."
    kill "$pid" 2>/dev/null || true

    # Wait for process to stop
    count=0
    while kill -0 "$pid" 2>/dev/null && [ $count -lt 10 ]; do
        sleep 1
        count=$((count + 1))
    done

    if kill -0 "$pid" 2>/dev/null; then
        echo "Force killing..."
        kill -9 "$pid" 2>/dev/null || true
    fi

    rm -f "$PID_FILE"
    echo "Server stopped"
}

do_status() {
    # Parse --logs-dir
    LOGS_DIR="$SCRIPT_DIR/.tmp"
    while [ $# -gt 0 ]; do
        case "$1" in
            --logs-dir)
                LOGS_DIR="$2"
                shift 2
                ;;
            *)
                shift
                ;;
        esac
    done
    PID_FILE="$LOGS_DIR/server.pid"
    LOG_FILE="$LOGS_DIR/server.log"

    if is_running; then
        echo "Server is running (PID: $(cat "$PID_FILE"))"
        echo "Logs: $LOG_FILE"
        echo ""
        # Show most recent INFO line (startup parameters)
        startup_line=$(grep "INFO.*startup:" "$LOG_FILE" 2>/dev/null | tail -n 1)
        if [ -n "$startup_line" ]; then
            echo "$startup_line"
        else
            echo "(no startup info found)"
        fi
    else
        echo "Server is not running"
        rm -f "$PID_FILE" 2>/dev/null || true
    fi
}

# Main
if [ $# -lt 1 ]; then
    usage
fi

COMMAND="$1"
shift

case "$COMMAND" in
    start)
        do_start "$@"
        ;;
    stop)
        do_stop "$@"
        ;;
    status)
        do_status "$@"
        ;;
    restart)
        do_stop "$@"
        do_start "$@"
        ;;
    *)
        usage
        ;;
esac
