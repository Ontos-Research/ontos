"""The stdio bridge an AI client (Claude Code, Codex) uses to reach Ontos: it carries each MCP
message to the remote MCP door with the client's AI-client key (ADR 0096), and nothing else. Set
DATADEX_REMOTE_MCP_URL (the door, <ontos>/api/v1/mcp) and DATADEX_REMOTE_MCP_API_KEY_FILE (a file
holding the key, mode 600).

19 Dec 2026 (the red team of the connect kit): when a key file is named it is the key's only source,
and a key in the environment is ignored with a warning that never prints it; the file is refused when
it is a link, not a plain file, empty, or readable by anyone but its owner; a redirect is never
followed, so the key never goes to another address; and no error the bridge writes holds the key."""
import json
import os
import stat
import sys
from typing import Any, Dict, Optional
from urllib import error, request
from urllib.parse import urlparse


DEFAULT_REMOTE_MCP_URL = "http://127.0.0.1:8080/api/v1/mcp"


def remote_mcp_url() -> str:
    return os.environ.get("DATADEX_REMOTE_MCP_URL") or DEFAULT_REMOTE_MCP_URL


# Where a developer keeps their own AI-client key when the company's managed MCP file starts the
# bridge for everyone (deploy/README.md › The install kit): one key per person, mode 600.
DEFAULT_KEY_FILE = os.path.join(os.path.expanduser("~"), ".config", "ontos", "ai-client-key")
KEY_FILE_ENV = "DATADEX_REMOTE_MCP_API_KEY_FILE"
# A key given in a variable (the old setup lines exported one); never read when a key file is named.
KEY_ENVS = ("DATADEX_REMOTE_MCP_API_KEY", "DATADEX_API_KEY")
IGNORED_ENV = ("terazu bridge: {file} names the key file, so the key in {names} is ignored. Remove it from this "
               "environment (your shell profile, or the client's settings).\n")
# The most a key file is read (a key is far shorter): a wrong file named by mistake is not read whole.
KEY_FILE_MAX_BYTES = 64 * 1024


class KeyFileRefused(Exception):
    """A key file the bridge won't read, with a plain line saying how to fix it. Never holds the key."""


def _say(text: str) -> None:
    try:
        sys.stderr.write(text)
        sys.stderr.flush()
    except Exception:  # noqa: BLE001 (a warning never stops the bridge)
        pass


def read_key_file(path: str) -> str:
    """The key in ``path``, refused (KeyFileRefused) when the path is a link, not a plain file, empty, or readable or
    writable by anyone but its owner (as ssh refuses a private key). The file is opened without following a link and
    checked on the open file itself, so it can't be swapped between the check and the read."""
    try:
        if stat.S_ISLNK(os.lstat(path).st_mode):
            raise KeyFileRefused(f"The key file {path} is a link to another file. Terazu reads only the file itself: "
                                 f"remove the link and write the key into {path} (the first box in Door › Agents and "
                                 "keys does it).")
        fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
    except KeyFileRefused:
        raise
    except FileNotFoundError:
        raise KeyFileRefused(f"No key file at {path}. Write the key into it with the first box in Door › Agents and "
                             "keys.") from None
    except OSError as exc:
        raise KeyFileRefused(f"The key file {path} can't be read ({exc.strerror or 'refused'}). Make it a plain file "
                             f"only you can read: chmod 600 {path}") from None
    with os.fdopen(fd, "rb") as handle:
        info = os.fstat(handle.fileno())
        if not stat.S_ISREG(info.st_mode):
            raise KeyFileRefused(f"The key file {path} is not a plain file. Write the key into a file at {path}.")
        if os.name == "posix" and info.st_mode & 0o077:
            raise KeyFileRefused(f"The key file {path} can be read by other users on this machine (mode "
                                 f"{stat.S_IMODE(info.st_mode):o}). Make it yours only, then start the client again: "
                                 f"chmod 600 {path}")
        key = handle.read(KEY_FILE_MAX_BYTES).decode("utf-8", "replace").strip()
    if not key:
        raise KeyFileRefused(f"The key file {path} is empty. Write the key into it with the first box in Door › Agents "
                             "and keys.")
    return key


def remote_mcp_api_key() -> str:
    """The key. When DATADEX_REMOTE_MCP_API_KEY_FILE names a file, that file is its only source: a key in the
    environment is then ignored, with a warning on stderr that names the variable, never the key. Otherwise a key in
    the environment, else the default key file when there is one. KeyFileRefused for a file it won't read."""
    named = os.environ.get(KEY_FILE_ENV)
    if named:
        given = [name for name in KEY_ENVS if os.environ.get(name)]
        if given:
            _say(IGNORED_ENV.format(file=KEY_FILE_ENV, names=" and ".join(given)))
        return read_key_file(named)
    key = next((os.environ[name] for name in KEY_ENVS if os.environ.get(name)), "")
    if key:
        return key.strip()
    if os.path.lexists(DEFAULT_KEY_FILE):
        return read_key_file(DEFAULT_KEY_FILE)
    return ""


def send(message: Dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(message, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def error_response(request_id: Any, code: int, message: str) -> Dict[str, Any]:
    return {"jsonrpc": "2.0", "id": request_id, "error": {"code": code, "message": message}}


def _door_host(url: str) -> str:
    return (urlparse(url).hostname or "").lower()


class _NoRedirect(request.HTTPRedirectHandler):
    """A redirect is never followed: urllib would send it on with every header, the key's included, to whatever
    address it names, from https to http too. The Door itself never redirects, so a redirect means the address set is
    not the Door's own (a reverse proxy sending http to https, or something else); the bridge says where it pointed
    instead, and the person sets that address if it is their Terazu. Chosen over following same-origin https only: it
    is stricter, and it still works behind a reverse proxy, since the address to set is the one the console shows."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):  # urllib's hook: None is "not followed"
        return None


def _opener(url: str):
    """The Door on this very machine is never reached through a web proxy: a proxy set in the environment (a company's
    outbound proxy) can't reach this machine's loopback address and answers for it with its own error page. No opener
    follows a redirect (_NoRedirect)."""
    if _door_host(url) in ("127.0.0.1", "localhost", "::1"):
        return request.build_opener(request.ProxyHandler({}), _NoRedirect())
    return request.build_opener(_NoRedirect())


def _proxy_refused(url: str) -> str:
    host = _door_host(url) or "the Door's host"
    return ("A web proxy between this machine and Terazu refused the call (HTTP 407, Proxy Authorization Required). "
            "The Door is inside your network, so the call should not go through the proxy: add the Door's host to "
            f"NO_PROXY for this MCP server (for example  -e NO_PROXY={host} -e no_proxy={host} ), or use "
            "http://127.0.0.1:<port>/api/v1/mcp when Terazu runs on this machine.")


def _redirect_refused(url: str, location: Any) -> str:
    target = urlparse(str(location or ""))
    where = f"{target.scheme}://{target.hostname}" if target.scheme and target.hostname else "another address"
    if target.port:
        where += f":{target.port}"
    return (f"The Door's address ({url}) answered with a redirect to {where}. The bridge never follows a redirect, so "
            "your key stays with the address you set. If that is your Terazu, set DATADEX_REMOTE_MCP_URL to the address "
            "it points at (https, ending in /api/v1/mcp), and start the client again.")


def _without_key(text: str, key: str) -> str:
    """Any text the bridge writes, with the key taken out wherever it appears."""
    return text.replace(key, "[the key]") if key and len(key) >= 8 else text


def call_remote_mcp(message: Dict[str, Any]) -> Dict[str, Any]:
    try:
        api_key = remote_mcp_api_key()
    except KeyFileRefused as refused:
        return error_response(message.get("id"), -32001, str(refused))
    if not api_key:
        return error_response(message.get("id"), -32001, "No key: set DATADEX_REMOTE_MCP_API_KEY_FILE to the file that "
                              "holds your key (mode 600), as the first box in Door › Agents and keys does.")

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
        if 300 <= exc.code < 400:
            location = exc.headers.get("Location") if exc.headers is not None else None
            return error_response(message.get("id"), -32000, _redirect_refused(remote_mcp_url(), location))
        body = exc.read().decode("utf-8", "replace") if exc.fp is not None else ""
        try:
            payload = json.loads(body)
            message_text = payload.get("error", {}).get("message") or body
        except (json.JSONDecodeError, AttributeError):
            message_text = body or str(exc)
        return error_response(message.get("id"), -32000,
                              _without_key(f"Remote MCP HTTP {exc.code}: {message_text}", api_key))
    except Exception as exc:
        return error_response(message.get("id"), -32000, _without_key(f"Remote MCP call failed: {exc}", api_key))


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
