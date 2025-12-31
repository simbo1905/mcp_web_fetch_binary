# web-fetch-binary-mcp

An MCP server for binary file downloads with filesystem sandboxing, matching Claude's Filesystem connector API.

## Installation

```bash
uv pip install .
```

Or for development:

```bash
uv pip install -e .
```

## Usage

### stdio transport (default)

```bash
web-fetch-binary-mcp --allowed-folders "/path/to/dir1,/path/to/dir2"
```

### SSE transport

```bash
web-fetch-binary-mcp --allowed-folders "/path/to/dir" --sse
```

With custom host/port (for VMs, containers, or NAT):

```bash
web-fetch-binary-mcp --allowed-folders "/path/to/dir" --sse --sse-host 0.0.0.0 --sse-port 9000
```

## CLI Arguments

| Argument | Required | Default | Description |
|----------|----------|---------|-------------|
| `--allowed-folders` | Yes | - | Comma-separated list of directories the server can write to |
| `--sse` | No | false | Use SSE transport instead of stdio |
| `--sse-host` | No | 127.0.0.1 | Host to bind SSE server (use 0.0.0.0 for all interfaces) |
| `--sse-port` | No | 8000 | Port for SSE transport |

## Tools

### `list_allowed_directories`

Returns the list of directories that this server is allowed to access.

**Returns:**
```json
{
  "allowed_directories": ["/abs/path1", "/abs/path2"]
}
```

### `web_fetch_binary`

Fetch a binary file from a URL and save it to an allowed directory.

**Parameters:**
- `url` (string): HTTP/HTTPS URL to fetch
- `destination` (string): Absolute or relative path where to save the file

**Returns:**
```json
{
  "success": true,
  "path": "/canonical/absolute/path/to/file",
  "size_bytes": 12345,
  "error": null
}
```

**Error Response:**
```json
{
  "success": false,
  "path": "/attempted/path",
  "size_bytes": 0,
  "error": "Path outside allowed directories"
}
```

## Security

The server enforces filesystem sandboxing:

1. All destination paths are resolved to canonical absolute paths using `realpath`
2. Paths are validated to be inside one of the allowed directories
3. Path traversal attempts (e.g., `../`) are detected and rejected
4. Parent directories are created automatically if needed (within allowed paths)
5. SSE transport defaults to localhost (127.0.0.1) for security

## Building

### macOS/Linux
Build a standalone binary with PyInstaller:

```bash
./pack.sh
```

### Windows (PowerShell)
```powershell
.\pack.ps1
```

This creates `dist/web-fetch-binary-mcp` (or `.exe` on Windows).

## Running with Wrapper Scripts

The `run.sh` (macOS/Linux) and `run.ps1` (Windows) scripts provide process management for the packed binary.

### macOS/Linux

```bash
# Start server (SSE mode)
./run.sh start --allowed-folders ~/Downloads

# Check status
./run.sh status

# Stop server
./run.sh stop

# Restart with different settings
./run.sh restart --allowed-folders ~/Downloads --sse-host 0.0.0.0 --sse-port 9000

# Development mode (uses uv run instead of binary)
./run.sh start --allowed-folders ~/Downloads --debug
```

### Windows (PowerShell)

```powershell
# Start server (SSE mode)
.\run.ps1 start -AllowedFolders "$HOME\Downloads"

# Check status
.\run.ps1 status

# Stop server
.\run.ps1 stop

# Restart with different settings
.\run.ps1 restart -AllowedFolders "$HOME\Downloads" -SseHost 0.0.0.0 -SsePort 9000

# Development mode
.\run.ps1 start -AllowedFolders "$HOME\Downloads" -Debug
```

## Claude Desktop Configuration

### Logging and redirection (stdio)

For stdio transport, stdout is reserved for the MCP protocol. All logs should go to stderr, and redirection is handled by your launcher or wrapper script (Claude Desktop does not perform shell redirection in `command`/`args`). Use a wrapper if you want persistent logs.

Example wrapper (macOS/Linux):

```bash
#!/bin/sh
exec /path/to/web-fetch-binary-mcp/dist/web-fetch-binary-mcp "$@" 2>> /path/to/logs/web-fetch-binary-mcp.log
```

Example wrapper (PowerShell):

```powershell
@"
& "C:\path\to\web-fetch-binary-mcp\dist\web-fetch-binary-mcp.exe" @args 2>> "C:\logs\web-fetch-binary-mcp.log"
"@
```

For long-running development with SSE, the provided `./run.sh` script already redirects stderr to a log file and manages a PID.

### stdio transport (packed binary)

```json
{
  "mcpServers": {
    "web-fetch-binary": {
      "command": "/path/to/web-fetch-binary-mcp/dist/web-fetch-binary-mcp",
      "args": [
        "--allowed-folders",
        "~/Downloads"
      ]
    }
  }
}
```

### stdio transport (uv)

```json
{
  "mcpServers": {
    "web-fetch-binary": {
      "command": "uv",
      "args": [
        "run",
        "--directory",
        "/path/to/web-fetch-binary-mcp",
        "web-fetch-binary-mcp",
        "--allowed-folders",
        "~/Downloads"
      ]
    }
  }
}
```

### SSE transport

Start the server:

```bash
./run.sh start --allowed-folders ~/Downloads
```

Then configure Claude Desktop:

```json
{
  "mcpServers": {
    "web-fetch-binary": {
      "url": "http://127.0.0.1:8000/sse"
    }
  }
}
```

## Claude Code CLI

Add to Claude Code using the CLI:

```bash
# SSE transport (server must be running)
claude mcp add --transport sse web-fetch-binary http://127.0.0.1:8000/sse

# stdio transport (packed binary)
claude mcp add web-fetch-binary -- /path/to/dist/web-fetch-binary-mcp --allowed-folders ~/Downloads
```

## License

MIT
