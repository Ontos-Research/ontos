# Ontos

Self-hosted, AI-agentic data integration platform. A **control plane** (API +
operator console) and a **secure agent** run on your own Linux host; the agent
connects out to your Oracle / SQL Server / PostgreSQL. Your data never leaves
your network — only metadata reaches the control plane, and verification of your
license is fully offline (works air-gapped).

## What does it do?

- [`docs/what-is-ontos.md`](docs/what-is-ontos.md) — the product in one page
- [`docs/using-ontos.md`](docs/using-ontos.md) — which features to use for which goal, path by path
- [`docs/capabilities.md`](docs/capabilities.md) — capability map: discovery, semantic
  contract, governance, answers
- [`docs/ai-access.md`](docs/ai-access.md) — connect Claude Code or any MCP client to a
  running instance (authenticated, audited, read-only)

Evaluating this repo with an AI assistant? Point it at [`AGENTS.md`](AGENTS.md).

## Before you install

- **A Linux host with Docker** (compose plugin), ~2 GB free disk, a free port.
- **Run it on an internal / trusted network** — behind your firewall or VPN. The
  console has **no built-in user authentication** (trusted-network model). Do not
  expose it directly to the public internet.
- **Network reachability** from the host to your data sources and to an LLM
  endpoint (OpenAI/Groq public API, or an in-network OpenAI-compatible endpoint).
- **A license key** — issued by Ontos Research. The images are free to download;
  a valid license is required to run.

## Install

**1. (Recommended) Verify the images are genuinely from Ontos Research.** They are
public and signed with [cosign](https://docs.sigstore.dev/); `cosign.pub` is in
this repo (no registry login needed):

```bash
cosign verify --key cosign.pub ghcr.io/ontos-research/ontos/control-plane:0.1.66
cosign verify --key cosign.pub ghcr.io/ontos-research/ontos/secure-agent:0.1.66
```

**2. Configure and run:**

```bash
git clone https://github.com/ontos-research/ontos.git
cd ontos
cp .env.example .env
#   edit .env → paste ONTOS_LICENSE and DATADEX_SEED_LLM_API_KEY
./install.sh
```

`install.sh` verifies the license, pulls the images, generates secrets, seeds a
workspace, and boots. Open:

```
http://<this-host>:8080/operator
```

The control plane **will not start without a valid license** (`ONTOS_LICENSE`, or a
file mounted at `/app/license.key`). A default workspace is seeded and a secure agent
auto-enrolls. Sign-in is on from the first start: `install.sh` prints a one-time link
for the first owner's account (again any time with
`docker compose exec control-plane python3 apps/api/main.py setup-link`). Choose the
workspace's model in **Settings → Assistant** if you left it blank.

## The Ontos assistant (optional)

The console's Chat working as an agent: it reaches your data only through the Door,
asks you on a card before it sees a withheld figure or column, shows a result's rows
to you alone, and records what it learns as notes. It works in one workspace.

1. In that workspace, choose the model in **Settings → Assistant**: Claude on Vertex AI
   (Google Cloud), or Claude with an Anthropic API key (`sk-ant-api…`).
2. In `.env`, name the workspace by its id, slug or name:
   `ONTOS_ASSISTANT_WORKSPACE=default`
3. Run `./install.sh --update`.

That starts one more container, `assistant`, from the control plane's image: it holds
none of the control plane's secrets, publishes no port, and calls the model the
workspace chose. If it is off, the Chat says why in a line above the earlier chat, and
`./install.sh --logs assistant` shows the same in its log. After changing the model in
Settings → Assistant, run `./install.sh --update` again. Blank the line to turn it off.

The assistant follows the install's own model routing. With `DATADEX_LLM_PROVIDER` set in
`.env`, it uses that provider, or stays off and says so where that is not Claude on
Vertex AI or Claude with an Anthropic API key (a local model, for example).

## Connecting your data

The bundled agent reaches sources on the same network as this host. Oracle (incl.
legacy password verifiers — Instant Client is bundled), SQL Server (ODBC Driver 18),
and PostgreSQL are built in. Add connections in **Settings → Connections**. For a
source on a different network segment, run an additional agent there (ask us).

## Behind a corporate proxy

If this host reaches the internet only through a proxy — especially one that does
**TLS interception** (re-signs HTTPS with a private root CA, e.g. Cisco WSA) — set
these in `.env` before installing. The containers inherit neither the host's proxy
nor its CA trust, so both must be given explicitly:

```
HTTP_PROXY=http://proxy.corp.example:3128
HTTPS_PROXY=http://proxy.corp.example:3128
NO_PROXY=.corp.example,10.0.0.0/8         # extra internal domains/CIDRs
# Only if the proxy intercepts TLS — a host CA bundle that INCLUDES the proxy root CA:
ONTOS_CA_BUNDLE=/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem   # RHEL
```

Then `./install.sh` (or `--update`). LLM calls route through the proxy and trust the
intercepted certificates; loopback + internal traffic (Postgres, the agent, the
healthcheck) always stay off the proxy. No rebuild needed.

If the container rejects the proxy's CA with `CERTIFICATE_VERIFY_FAILED: Missing
Authority Key Identifier` (a non-compliant corporate CA that the host tolerates but
modern OpenSSL doesn't) and it can't be corrected, add `ONTOS_TLS_SKIP_VERIFY=1` to
`.env` to skip verification on LLM egress — reasonable only because the proxy already
terminates the TLS.

## License states

Offline Ed25519, verified at startup and live during operation:

| State | Behavior |
|---|---|
| valid | full operation |
| expired ≤ 14 days | operates, warns to renew |
| expired > 14 days | boots **read-only** (existing data readable; new runs blocked) |
| missing / invalid | control plane will not start |

Check the current state any time: `curl http://<host>:8080/api/v1/license`.

## Update

```bash
git pull                   # the current install.sh and compose files (your .env is untouched)
# set ONTOS_VERSION in .env to the new release (0.1.66), then:
./install.sh --update      # pulls new images, recreates, keeps your data
```

New in 0.1.66, all off until someone switches them on:

- A rule on the Learned page can carry the exact condition a person stated. Once a person
  confirms it, the assistant can filter by it through the Door, even on closed columns,
  without seeing the condition's values.
- On the Door page a workspace owner can open a dataset's stored procedures or query
  history to the hosted model, per dataset and per kind. A value compared with a classified
  column stays withheld.

From 0.1.65 the assistant's chats are kept across updates. They were not before: the update
*to* 0.1.65 from an older release starts the assistant with no earlier chats (what those chats
recorded on the Learned page and the Trail is unaffected).

`install.sh --update` adds any setting a newer version needs to `.env` (it generates
them) and keeps everything else. Coming from a version before 0.1.60: sign-in is now
required, and the first owner's account is made from the one-time link above.

## Manage

```bash
docker compose ps
docker compose logs -f control-plane
docker compose logs -f secure-agent
docker compose down          # stop (keeps data)
docker compose down -v       # stop and wipe all data
```

## License & support

The Ontos images are **licensed software, not open source** — see [LICENSE](LICENSE).
They're free to download; a valid license key is required to run. For a license
key, a new version, or support, contact Ontos Research.
