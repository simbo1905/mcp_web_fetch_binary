"""MCP server for binary file downloads with filesystem sandboxing."""

import argparse
import logging
import os
import sys
from pathlib import Path

import httpx
from mcp.server.fastmcp import FastMCP

# Configure logging to stderr
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    stream=sys.stderr
)
logger = logging.getLogger(__name__)

# Global storage for allowed directories
_allowed_directories: list[str] = []


def parse_allowed_folders(folders_str: str) -> list[str]:
    """Parse comma-separated folder list and resolve to canonical paths."""
    folders = [f.strip() for f in folders_str.split(",") if f.strip()]
    resolved = []

    for folder in folders:
        path = Path(folder).expanduser().resolve()
        canonical = os.path.realpath(path)

        if not os.path.isdir(canonical):
            logger.error("'%s' is not a valid directory", folder)
            logging.shutdown()
            sys.exit(1)

        resolved.append(canonical)

    return resolved


def is_path_allowed(destination: str, allowed_dirs: list[str]) -> tuple[bool, str]:
    """Check if destination path is within an allowed directory.

    Returns:
        Tuple of (is_allowed, canonical_path)
    """
    dest_path = Path(destination).expanduser()

    # For new files, resolve the parent directory
    if not dest_path.exists():
        parent = dest_path.parent
        if not parent.exists():
            # Walk up to find an existing ancestor
            existing_ancestor = parent
            while not existing_ancestor.exists():
                existing_ancestor = existing_ancestor.parent
            canonical = os.path.realpath(existing_ancestor) + str(dest_path)[len(str(existing_ancestor)):]
            canonical = os.path.normpath(canonical)
        else:
            canonical = os.path.join(os.path.realpath(parent), dest_path.name)
    else:
        canonical = os.path.realpath(dest_path)

    for allowed in allowed_dirs:
        try:
            # Python 3.9+ method
            if Path(canonical).is_relative_to(allowed):
                return True, canonical
        except AttributeError:
            # Fallback for older Python
            if os.path.commonpath([allowed, canonical]) == allowed:
                return True, canonical

    return False, canonical


def create_server(host: str = "127.0.0.1", port: int = 8000) -> FastMCP:
    """Create and configure the MCP server with tools."""
    mcp = FastMCP("web-fetch-binary", host=host, port=port)

    @mcp.tool()
    async def list_allowed_directories() -> dict:
        """Returns the list of directories that this server is allowed to access.

        Returns:
            Dictionary with 'allowed_directories' key containing list of absolute paths.
        """
        return {"allowed_directories": _allowed_directories}

    @mcp.tool()
    async def web_fetch_binary(url: str, destination: str) -> dict:
        """Fetch binary file from URL and save to allowed directory.

        Args:
            url: HTTP/HTTPS URL to fetch
            destination: Absolute or relative path where to save file

        Returns:
            Dictionary with success status, path, size_bytes, and error if any.
        """
        logger.debug("Fetch request: %s -> %s", url, destination)

        # Validate URL
        if not url.startswith(("http://", "https://")):
            logger.error("Invalid URL: %s", url)
            return {
                "success": False,
                "path": None,
                "size_bytes": 0,
                "error": "Invalid URL: must start with http:// or https://"
            }

        # Check if destination is within allowed directories
        is_allowed, canonical_path = is_path_allowed(destination, _allowed_directories)

        if not is_allowed:
            logger.error("Path outside allowed directories: %s", canonical_path)
            return {
                "success": False,
                "path": canonical_path,
                "size_bytes": 0,
                "error": "Path outside allowed directories"
            }

        try:
            # Create parent directories if needed
            dest_path = Path(canonical_path)
            dest_path.parent.mkdir(parents=True, exist_ok=True)

            # Fetch the URL
            logger.debug("Fetching: %s", url)
            async with httpx.AsyncClient(follow_redirects=True, timeout=60.0) as client:
                response = await client.get(url)
                response.raise_for_status()
                content = response.content

            # Write binary content to file
            dest_path.write_bytes(content)
            size = len(content)

            logger.debug("Saved %d bytes to %s", size, canonical_path)
            return {
                "success": True,
                "path": canonical_path,
                "size_bytes": size,
                "error": None
            }

        except httpx.HTTPStatusError as e:
            logger.error("HTTP error fetching %s: %s %s", url, e.response.status_code, e.response.reason_phrase)
            return {
                "success": False,
                "path": canonical_path,
                "size_bytes": 0,
                "error": f"HTTP error {e.response.status_code}: {e.response.reason_phrase}"
            }
        except httpx.RequestError as e:
            logger.error("Network error fetching %s: %s", url, e)
            return {
                "success": False,
                "path": canonical_path,
                "size_bytes": 0,
                "error": f"Network error: {str(e)}"
            }
        except PermissionError as e:
            logger.error("Permission denied writing %s: %s", canonical_path, e)
            return {
                "success": False,
                "path": canonical_path,
                "size_bytes": 0,
                "error": f"Permission denied: {str(e)}"
            }
        except OSError as e:
            logger.error("File system error writing %s: %s", canonical_path, e)
            return {
                "success": False,
                "path": canonical_path,
                "size_bytes": 0,
                "error": f"File system error: {str(e)}"
            }

    return mcp


def main():
    """Main entry point for the MCP server."""
    global _allowed_directories

    parser = argparse.ArgumentParser(
        description="MCP server for binary file downloads with filesystem sandboxing"
    )
    parser.add_argument(
        "--allowed-folders",
        type=str,
        required=True,
        help="Comma-separated list of allowed directories"
    )
    parser.add_argument(
        "--sse",
        action="store_true",
        help="Use SSE transport instead of stdio"
    )
    parser.add_argument(
        "--sse-host",
        type=str,
        default="127.0.0.1",
        help="Host for SSE transport (default: 127.0.0.1)"
    )
    parser.add_argument(
        "--sse-port",
        type=int,
        default=8000,
        help="Port for SSE transport (default: 8000)"
    )

    args = parser.parse_args()

    # Parse and validate allowed folders
    _allowed_directories = parse_allowed_folders(args.allowed_folders)

    if not _allowed_directories:
        logger.error("No valid allowed folders specified")
        logging.shutdown()
        sys.exit(1)

    # Log startup parameters as first INFO line
    if args.sse:
        logger.info("startup: transport=sse host=%s port=%d allowed_directories=%s",
                    args.sse_host, args.sse_port, _allowed_directories)
        mcp = create_server(host=args.sse_host, port=args.sse_port)
        mcp.run(transport="sse")
    else:
        logger.info("startup: transport=stdio allowed_directories=%s", _allowed_directories)
        mcp = create_server()
        mcp.run()


if __name__ == "__main__":
    main()
