"""The stdio bridge an AI client (Claude Code, Codex) uses to reach Ontos: it carries each MCP
message to the remote MCP door with the client's AI-client key (ADR 0096), and nothing else. Set
DATADEX_REMOTE_MCP_URL (the door, <ontos>/api/v1/mcp) and DATADEX_REMOTE_MCP_API_KEY (the key)."""
import json
import os
import sys
from typing import Any, Dict, Optional
from urllib import error, request


DEFAULT_REMOTE_MCP_URL = "http://127.0.0.1:8080/api/v1/mcp"


def remote_mcp_url() -> str:
    return os.environ.get("DATADEX_REMOTE_MCP_URL") or DEFAULT_REMOTE_MCP_URL


# Where a developer keeps their own AI-client key when the company's managed MCP file starts the
# bridge for everyone (deploy/README.md › The install kit): one key per person, mode 600.
DEFAULT_KEY_FILE = os.path.join(os.path.expanduser("~"), ".config", "ontos", "ai-client-key")


def remote_mcp_api_key() -> str:
    key = os.environ.get("DATADEX_REMOTE_MCP_API_KEY") or os.environ.get("DATADEX_API_KEY") or ""
    if key:
        return key
    path = os.environ.get("DATADEX_REMOTE_MCP_API_KEY_FILE") or DEFAULT_KEY_FILE
    try:
        with open(path, encoding="utf-8") as handle:
            return handle.read().strip()
    except OSError:
        return ""


def send(message: Dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(message, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def error_response(request_id: Any, code: int, message: str) -> Dict[str, Any]:
    return {"jsonrpc": "2.0", "id": request_id, "error": {"code": code, "message": message}}


def _door_host(url: str) -> str:
    from urllib.parse import urlparse
    return (urlparse(url).hostname or "").lower()


def _opener(url: str):
    """The Door on this very machine is never reached through a web proxy: a proxy set in the environment (a company's
    outbound proxy) can't reach this machine's loopback address and answers for it with its own error page."""
    if _door_host(url) in ("127.0.0.1", "localhost", "::1"):
        return request.build_opener(request.ProxyHandler({}))
    return request.build_opener()


def _proxy_refused(url: str) -> str:
    host = _door_host(url) or "the Door's host"
    return ("A web proxy between this machine and Terazu refused the call (HTTP 407, Proxy Authorization Required). "
            "The Door is inside your network, so the call should not go through the proxy: add the Door's host to "
            f"NO_PROXY for this MCP server (for example  -e NO_PROXY={host} -e no_proxy={host} ), or use "
            "http://127.0.0.1:<port>/api/v1/mcp when Terazu runs on this machine.")


def call_remote_mcp(message: Dict[str, Any]) -> Dict[str, Any]:
    api_key = remote_mcp_api_key()
    if not api_key:
        return error_response(message.get("id"), -32001, "Missing DATADEX_REMOTE_MCP_API_KEY (or the key file "
                              "~/.config/ontos/ai-client-key, or DATADEX_REMOTE_MCP_API_KEY_FILE)")

    payload = json.dumps(message).encode("utf-8")
    req = request.Request(
        remote_mcp_url(),
        data=payload,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {api_key}",
        },
        method="POST",
    )
    try:
        # Long enough for a build run's wrappers at their longest (600 s each, ADR 0097) and the agent's
        # margin; DATADEX_REMOTE_MCP_TIMEOUT changes it.
        with _opener(remote_mcp_url()).open(req, timeout=float(os.environ.get("DATADEX_REMOTE_MCP_TIMEOUT") or 900)) as response:
            return json.loads(response.read().decode("utf-8"))
    except error.HTTPError as exc:
        if exc.code == 407:
            return error_response(message.get("id"), -32000, _proxy_refused(remote_mcp_url()))
        body = exc.read().decode("utf-8", "replace")
        try:
            payload = json.loads(body)
            message_text = payload.get("error", {}).get("message") or body
        except json.JSONDecodeError:
            message_text = body or str(exc)
        return error_response(message.get("id"), -32000, f"Remote MCP HTTP {exc.code}: {message_text}")
    except Exception as exc:
        return error_response(message.get("id"), -32000, f"Remote MCP call failed: {exc}")


def handle_request(message: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    if message.get("id") is None:
        if message.get("method") in {"notifications/initialized", "notifications/cancelled"}:
            return None
        return None
    return call_remote_mcp(message)


def main() -> int:
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            message = json.loads(line)
        except json.JSONDecodeError as exc:
            send(error_response(None, -32700, f"Parse error: {exc.msg}"))
            continue
        response = handle_request(message)
        if response is not None:
            send(response)
    return 0


if __name__ == "__main__":
    sys.exit(main())
