# web-fetch-binary-mcp

An MCP server for binary file downloads with filesystem sandboxing, matching Claude's Filesystem connector API. This came about when Sonnet said to me: 

> I'm stuck - the Filesystem tools can't download from URLs, web_fetch gives me binary data but I can't write binary files with create_file, and bash is sandboxed - Claude Sonnet 4.5

So this tool has a `list_directories` that I suggested should be similar to the FileSystem Connector, and a `web_fetch_binary` that should be similar to the standard test method it got stuck on. 

Having said that, this code was engineered with Opus 4.5, manually tested in Claude Desktop, then reviewed and documented by gpt-5.2-codex and gemini-3-pro. YMMV. 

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

## Usage

### SSE transport

Start the server:

```bash
./run.sh start --allowed-folders ~/Downloads
```

Then configure your MCP Host with (Claude Desktop Does Not Support See below)):

```json
{
  "mcpServers": {
    "web-fetch-binary": {
      "url": "http://127.0.0.1:8000/sse"
    }
  }
}
```

## General MCP stdio transport (packed binary)

```json
{
  "mcpServers": {
    "web-fetch-binary": {
      "command": "/path/to/web-fetch-binary-mcp/dist/web-fetch-binary-mcp-<os>-<arch>",
      "args": [
        "--allowed-folders",
        "~/Downloads"
      ]
    }
  }
}
```

### General MCP stdio transport (uv dev mode)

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



## Claude Desktop Configuration

Claude Desktop as at 1st Jan 2026 does not like to use sse yet I like to run the sse version so I run with a bridge in my `claude_desktop_config.json` I have:

```
    "web-fetch-binary": {
      "command": "npx",
      "args": [
        "-y",
        "mcp-remote",
        "http://127.0.0.1:8000/sse",
        "--allow-http"
      ]
    },
```

Then I run the actual see process out of my git repo local checkout: 

```
➜  mcp_web_fetch_binary git:(main) ./run.sh start --allowed-folders "~/Documents,~/Downloads"
Starting server...
Server started (PID: 88154)
SSE endpoint: http://127.0.0.1:8000/sse
INFO:     127.0.0.1:50493 - "GET /sse HTTP/1.1" 200 OK
INFO:     127.0.0.1:50494 - "GET /.well-known/oauth-authorization-server HTTP/1.1" 404 Not Found
INFO:     127.0.0.1:50494 - "POST /sse HTTP/1.1" 405 Method Not Allowed
INFO:     127.0.0.1:50494 - "GET /sse HTTP/1.1" 200 OK
INFO:     127.0.0.1:50495 - "POST /messages/?session_id=7d2883226d9548f88c26aa07f02b9028 HTTP/1.1" 202 Accepted
INFO:     127.0.0.1:50495 - "POST /messages/?session_id=7d2883226d9548f88c26aa07f02b9028 HTTP/1.1" 202 Accepted
INFO:     127.0.0.1:50496 - "POST /messages/?session_id=7d2883226d9548f88c26aa07f02b9028 HTTP/1.1" 202 Accepted
INFO:     127.0.0.1:50497 - "POST /messages/?session_id=7d2883226d9548f88c26aa07f02b9028 HTTP/1.1" 202 Accepted
INFO:     127.0.0.1:50498 - "POST /messages/?session_id=7d2883226d9548f88c26aa07f02b9028 HTTP/1.1" 202 Accepted
INFO:     127.0.0.1:50508 - "POST /messages/?session_id=7d2883226d9548f88c26aa07f02b9028 HTTP/1.1" 202 Accepted
```

## Claude Code

My suggestion is use ./run.sh to run the local packed binary:

```bash
./run.sh start --allowed-folders "~/Documents,~/Downloads"
Starting server...
Server started (PID: 88154)
SSE endpoint: http://127.0.0.1:8000/sse
```

Then tell CC to use that:

`claude mcp add --transport http web-fetch-binary http://127.0.0.1:8000/sse`


## Troubleshooting

### macOS: "App is damaged and can't be opened"

If you download the binary or move it to another computer, macOS Gatekeeper may block it because it is not code-signed, falsely claiming it is "damaged".

To fix this, remove the quarantine attribute:

```bash
xattr -d com.apple.quarantine dist/web-fetch-binary-mcp-darwin-arm64
# (Replace the filename with your specific architecture binary)
```


## Building

### macOS/Linux
Build a standalone binary with PyInstaller:

```bash
./pack.sh
```

This creates a binary with the platform and architecture in the name, for example: `dist/web-fetch-binary-mcp-darwin-arm64` or `dist/web-fetch-binary-mcp-linux-x64`.

### Windows (PowerShell)
```powershell
.\pack.ps1
```

This creates `dist/web-fetch-binary-mcp-windows-x64.exe` (or `arm64` depending on your system).

## Running with Wrapper Scripts

The `run.sh` (macOS/Linux) and `run.ps1` (Windows) scripts automatically detect your system architecture to find and run the correct binary.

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

## License

MIT
