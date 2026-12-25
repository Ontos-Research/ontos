"""The stdio bridge an AI client (Claude Code, Codex) uses to reach Ontos: it carries each MCP
message to the remote MCP door with the client's AI-client key (ADR 0096), and nothing else. Set
DATADEX_REMOTE_MCP_URL (the door, <ontos>/api/v1/mcp) and DATADEX_REMOTE_MCP_API_KEY_FILE (a file
holding the key, mode 600).

19 Dec 2026 (the red team of the connect kit): when a key file is named it is the key's only source,
and a key in the environment is ignored with a warning that never prints it; the file is refused when
it is a link, not a plain file, empty, or readable by anyone but its owner; a redirect is never
followed, so the key never goes to another address; and no error the bridge writes holds the key.

22 Dec 2026 (the review of pull request 394): with nothing named (a company's managed set-up, where the file that starts
the bridge is the same for everyone), the key is read from the file the console's first box writes, when there is one
key it could be; with several the bridge guesses none, since the key alone decides the workspace, and refuses until
~/.config/terazu/use says which; a refused key says which file it came from; a certificate Python doesn't trust says how to give it the company's CA."""
import json
import os
import re
import stat
import sys
import threading
from concurrent.futures import ThreadPoolExecutor, wait
from typing import Any, Dict, List, NoReturn, Optional, Set, Tuple
from urllib import error, request
from urllib.parse import urlparse


DEFAULT_REMOTE_MCP_URL = "http://127.0.0.1:8080/api/v1/mcp"


def remote_mcp_url() -> str:
    return os.environ.get("DATADEX_REMOTE_MCP_URL") or DEFAULT_REMOTE_MCP_URL


# Where a developer keeps their own AI-client keys, for a bridge that is told of no file (the company's managed MCP file
# starts it for everyone; deploy/README.md › The install kit). The console's first box writes each key to a file of its
# own in ~/.config/terazu, named by the key's first characters, the ones the console shows (apps/web/src/lib/helpers.ts,
# MCP_KEY_FILE). Two single files from before are read too: the same folder's (0.1.77's box) and ~/.config/ontos's.
KEY_FOLDER = os.path.join("~", ".config", "terazu")
KEY_FILE_NAME = re.compile(r"ai-client-key(?:-[A-Za-z0-9_-]{1,64})?")
OLD_KEY_FILE = os.path.join("~", ".config", "ontos", "ai-client-key")
# Which of several keys to use: a small file that holds one key's first characters, no secret, checked as a key file is.
USE_FILE = os.path.join(KEY_FOLDER, "use")
KEY_START = re.compile(r"ddx_[A-Za-z0-9_-]{12}")
KEY_START_CHARS = 16
USE_COMMAND = ("(umask 077; f=\"$HOME/.config/terazu/use\"; rm -f \"$f\"; printf '%s\\n' 'FIRST_CHARACTERS' > \"$f\")")
WHERE_TO_SET_UP = "Door › Agents and keys, \"Set up a client on a developer's machine\""
KEY_FILE_ENV = "DATADEX_REMOTE_MCP_API_KEY_FILE"
# A key given in a variable (the old setup lines exported one); never read when a key file is named.
KEY_ENVS = ("DATADEX_REMOTE_MCP_API_KEY", "DATADEX_API_KEY")
IGNORED_ENV = ("terazu bridge: {file} names the key file, so the key in {names} is ignored. Remove it from this "
               "environment (your shell profile, or the client's settings).\n")
# The most a key file is read (a key is far shorter): a wrong file named by mistake is not read whole.
KEY_FILE_MAX_BYTES = 64 * 1024


class KeyFileRefused(Exception):
    """A key file the bridge won't read, with a plain line saying how to fix it. Never holds the key."""


class KeyFileEmpty(KeyFileRefused):
    """A key file that holds nothing (an earlier box left one when no key was pasted)."""


def _say(text: str) -> None:
    try:
        sys.stderr.write(text)
        sys.stderr.flush()
    except Exception:  # noqa: BLE001 (a warning never stops the bridge)
        pass


def read_key_file(path: str) -> str:
    """The key in ``path`` (_read_own_file's checks)."""
    return _read_own_file(path, "key file", f"write the key into it with the first box in {WHERE_TO_SET_UP}.")


def _read_own_file(path: str, kind: str, remedy: str) -> str:
    """What ``path`` holds, refused (KeyFileRefused) when the path is a link, not a plain file, empty, or readable or
    writable by anyone but its owner (as ssh refuses a private key). The file is opened without following a link and
    checked on the open file itself, so it can't be swapped between the check and the read. ``kind`` and ``remedy``:
    what the refusal calls the file, and how to write it, to the end of the sentence (a command ends with nothing after it)."""
    fix = remedy[:1].upper() + remedy[1:]
    try:
        if stat.S_ISLNK(os.lstat(path).st_mode):
            raise KeyFileRefused(f"The {kind} {path} is a link to another file. Terazu reads only the file itself: "
                                 f"remove the link, then {remedy}")
        fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
    except KeyFileRefused:
        raise
    except FileNotFoundError:
        raise KeyFileRefused(f"No {kind} at {path}. {fix}") from None
    except OSError as exc:
        raise KeyFileRefused(f"The {kind} {path} can't be read ({exc.strerror or 'refused'}). Make it a plain file "
                             f"only you can read: chmod 600 {path}") from None
    with os.fdopen(fd, "rb") as handle:
        info = os.fstat(handle.fileno())
        if not stat.S_ISREG(info.st_mode):
            raise KeyFileRefused(f"The {kind} {path} is not a plain file. Remove it, then {remedy}")
        if os.name == "posix" and info.st_mode & 0o077:
            raise KeyFileRefused(f"The {kind} {path} can be read by other users on this machine (mode "
                                 f"{stat.S_IMODE(info.st_mode):o}). Make it yours only, then start the client again: "
                                 f"chmod 600 {path}")
        held = handle.read(KEY_FILE_MAX_BYTES).decode("utf-8", "replace").strip()
    if not held:
        raise KeyFileEmpty(f"The {kind} {path} is empty. {fix}")
    return held


def key_files() -> List[str]:
    """The key files a bridge told of none may read: each key's own in ~/.config/terazu, and the two single files from
    before. A link is one too, so that it is refused in a plain line, never passed over."""
    folder = os.path.expanduser(KEY_FOLDER)
    try:
        names = sorted(name for name in os.listdir(folder) if KEY_FILE_NAME.fullmatch(name))
    except OSError:
        names = []
    paths = [os.path.join(folder, name) for name in names] + [os.path.expanduser(OLD_KEY_FILE)]
    return [path for path in paths if os.path.lexists(path)]


def _said_as(key: str, path: str) -> str:
    """A key as a person can tell it: its first characters, which the console shows; a file that holds nothing shaped as
    a key is named by its place, never by what it holds."""
    start = key[:KEY_START_CHARS]
    return start if KEY_START.fullmatch(start) and len(key) > KEY_START_CHARS else f"what is in {path}"


def _refuse_which(lead: str, found: Dict[str, str]) -> NoReturn:
    names = ", ".join(sorted(_said_as(key, path) for key, path in found.items()))
    raise KeyFileRefused(f"{lead} The keys here start with: {names}. The key decides the workspace, so Terazu doesn't "
                         "guess. Choose one: run this line in a terminal with that key's first characters in place of "
                         f"FIRST_CHARACTERS, then try again: {USE_COMMAND}")


def _key_found() -> Tuple[str, str]:
    """(the key, its file) when no file is named and the environment holds none: the one ~/.config/terazu/use names, else
    the only key there is. Two files that hold one key count once, and an empty one holds none. Anything else is refused:
    a wrong key would read, and record, in another workspace."""
    found: Dict[str, str] = {}
    refused: List[Tuple[str, KeyFileRefused]] = []
    empty: List[KeyFileRefused] = []
    for path in key_files():
        try:
            found.setdefault(read_key_file(path), path)
        except KeyFileEmpty as problem:
            empty.append(problem)
        except KeyFileRefused as problem:
            refused.append((path, problem))
    use = os.path.expanduser(USE_FILE)
    if os.path.lexists(use):
        start = _read_own_file(use, "file", f"run this line with your key's first characters in place of "
                                            f"FIRST_CHARACTERS: {USE_COMMAND}")
        if not KEY_START.fullmatch(start):
            raise KeyFileRefused(f"The file {use} should hold the first {KEY_START_CHARS} characters of a key, as the "
                                 "console shows them, and nothing else. Run this line with them in place of "
                                 f"FIRST_CHARACTERS: {USE_COMMAND}")
        meant = [(key, path) for key, path in found.items() if key.startswith(start)]
        if len(meant) == 1:
            return meant[0]
        for path, problem in refused:
            if os.path.basename(path) == f"ai-client-key-{start}":
                raise problem
        lead = f"The file {use} names the key that starts with {start}, and no key file here holds it."
        if found:
            _refuse_which(lead, found)
        raise KeyFileRefused(f"{lead} Run the first box in {WHERE_TO_SET_UP}, for that key.")
    if refused:
        raise refused[0][1]
    if len(found) > 1:
        _refuse_which("Several keys are on this machine and nothing says which to use.", found)
    if found:
        return next(iter(found.items()))
    if empty:
        raise empty[0]
    return "", ""


def remote_mcp_key() -> Tuple[str, str]:
    """(the key, the file it was read from, "" for one from the environment). When DATADEX_REMOTE_MCP_API_KEY_FILE names
    a file, that file is its only source: a key in the environment is then ignored, with a warning on stderr that names
    the variable, never the key. Otherwise a key in the environment, else the one key _key_found can tell is meant.
    KeyFileRefused for a file it won't read, or when several keys could be meant."""
    named = os.environ.get(KEY_FILE_ENV)
    if named:
        given = [name for name in KEY_ENVS if os.environ.get(name)]
        if given:
            _say(IGNORED_ENV.format(file=KEY_FILE_ENV, names=" and ".join(given)))
        return read_key_file(named), named
    key = next((os.environ[name] for name in KEY_ENVS if os.environ.get(name)), "")
    if key:
        return key.strip(), ""
    return _key_found()


def remote_mcp_api_key() -> str:
    """The key alone (remote_mcp_key)."""
    return remote_mcp_key()[0]


_SENDING = threading.Lock()


def send(message: Dict[str, Any]) -> None:
    with _SENDING:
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


def _certificate_refused(url: str) -> str:
    host = _door_host(url) or "your Terazu"
    return (f"Python does not trust the certificate of {host}. If your company's own CA signed it, give this MCP server "
            "that CA's certificate file (PEM): add  --env SSL_CERT_FILE=/path/to/company-ca.pem  to the line that added "
            "it, or SSL_CERT_FILE to its env in the client's config, and start the client again. curl on a Mac trusts "
            "the keychain and Python does not, so the download can work where this call fails.")


def _without_key(text: str, key: str) -> str:
    """Any text the bridge writes, with the key taken out wherever it appears."""
    return text.replace(key, "[the key]") if key and len(key) >= 8 else text


# The fields of a tool's reply that hold a link for the person.
LINK_FIELDS = ("result_link", "receipt_link", "link")


def _whole_links(reply: Any, url: str) -> Any:
    """A link Terazu gives without its own address (its server isn't told one), with the address this bridge calls put in
    front, so the person can open it as it is."""
    result = reply.get("result") if isinstance(reply, dict) else None
    body = result.get("structuredContent") if isinstance(result, dict) else None
    if not isinstance(body, dict):
        return reply
    parsed = urlparse(url)
    base = f"{parsed.scheme}://{parsed.netloc.rpartition('@')[2]}{parsed.path.partition('/api/')[0].rstrip('/')}"
    for field in LINK_FIELDS:
        link = body.get(field)
        if isinstance(link, str) and link.startswith("/operator?"):
            body[field] = base + link
            for part in result.get("content") or []:
                if isinstance(part, dict) and isinstance(part.get("text"), str):
                    part["text"] = part["text"].replace(json.dumps(link), json.dumps(base + link))
    return reply


def call_remote_mcp(message: Dict[str, Any]) -> Dict[str, Any]:
    try:
        api_key, key_file = remote_mcp_key()
    except KeyFileRefused as refused:
        return error_response(message.get("id"), -32001, str(refused))
    if not api_key:
        return error_response(message.get("id"), -32001, f"No key. Run the first box in {WHERE_TO_SET_UP}: it keeps "
                              "your key in a file only you can read, where the bridge finds it. Or set "
                              f"{KEY_FILE_ENV} to a file of yours that holds it (mode 600).")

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
            return _whole_links(json.loads(response.read().decode("utf-8")), remote_mcp_url())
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
        if exc.code == 401 and key_file:
            message_text = f"{message_text} (the key was read from {key_file})"
        return error_response(message.get("id"), -32000,
                              _without_key(f"Remote MCP HTTP {exc.code}: {message_text}", api_key))
    except Exception as exc:
        if "CERTIFICATE_VERIFY_FAILED" in str(exc):
            return error_response(message.get("id"), -32000, _certificate_refused(remote_mcp_url()))
        return error_response(message.get("id"), -32000, _without_key(f"Remote MCP call failed: {exc}", api_key))


def handle_request(message: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    if message.get("id") is None:
        if message.get("method") in {"notifications/initialized", "notifications/cancelled"}:
            return None
        return None
    return call_remote_mcp(message)


def answer(message: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    """Sends the reply to one message, and gives it back. A failure of the bridge's own is that message's reply."""
    try:
        response = handle_request(message)
    except Exception as exc:  # noqa: BLE001 (the client would wait for ever, and the calls beside it still run)
        response = error_response(message.get("id"), -32603, f"The bridge failed ({type(exc).__name__}).")
    if response is not None:
        send(response)
    return response


# How many of the client's calls run side by side.
CALLS_AT_ONCE = 3


def read_only_tools(response: Any) -> Set[str]:
    """The tools a tools/list reply says only read (MCP's readOnlyHint). An older Terazu says it of none."""
    tools = ((response or {}).get("result") or {}).get("tools") or []
    return {tool["name"] for tool in tools if (tool.get("annotations") or {}).get("readOnlyHint") is True}


def main() -> int:
    """Calls of the tools the Door says only read run side by side; every other message runs alone, once those before it
    have ended and before the next is read, so what is written keeps the client's order."""
    reads: Set[str] = set()
    running: Set[Any] = set()
    with ThreadPoolExecutor(CALLS_AT_ONCE) as pool:
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            try:
                message = json.loads(line)
            except json.JSONDecodeError as exc:
                send(error_response(None, -32700, f"Parse error: {exc.msg}"))
                continue
            if message.get("id") is None:
                continue  # a notification: nothing is sent on, and nothing waits for it
            method = message.get("method")
            if method == "tools/call" and (message.get("params") or {}).get("name") in reads:
                running = {call for call in running if not call.done()} | {pool.submit(answer, message)}
                continue
            wait(running)
            response = answer(message)
            if method == "tools/list":
                reads = read_only_tools(response)
    return 0


if __name__ == "__main__":
    sys.exit(main())
