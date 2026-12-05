# AGENTS.md: orientation for AI assistants

You are probably reading this because someone pointed an AI coding assistant (Claude Code, Codex
or similar) at this repository, to learn what Terazu is, what it can do, or how to run an
installed copy. Start here.

## What this repository is

The self-host install kit for **Terazu**, by Ontos Research. Until 4 Dec 2026 the product was
named Ontos; this repository, the images, the settings (`ONTOS_*`), file names and commands keep
`ontos`. The product ships as two signed container images on GHCR (`control-plane`,
`secure-agent`). This repository holds what is needed to check, configure and run them on a
customer's own Linux host.

| File | Purpose |
|---|---|
| `README.md` | Install guide: what to have, check, configure, run, update |
| `.env.example` | The settings, copied to `.env` before the first run (registry, version, license, model, assistant) |
| `install.sh` | Generates keys, reads the license, pulls the images, starts the stack, prints the first owner's link; also `--update`, `--backup`, `--restore`, `--rotate-key`, `--support-bundle`, `--logs` |
| `docker-compose.yml` | The stack: PostgreSQL, the control plane, one secure agent |
| `docker-compose.*.yml` | Overlays `install.sh` adds when needed: the assistant, Vertex AI's key, a Claude Code token, HTTPS, a proxy's CA |
| `Caddyfile` | The HTTPS proxy's configuration |
| `agent-entrypoint.sh`, `sitecustomize.py` | Mounted into the containers by the compose file |
| `cosign.pub` | The public key that checks the images' signatures |
| `docs/` | What Terazu does and how to use it |
| `mcp/remote_mcp_stdio_bridge.py` | The bridge an MCP client (Claude Code, Codex) runs to reach Terazu's Door |

## What Terazu is

Terazu is for a company's data team. The team writes down what its data means (business things,
their tables, the joins between them, the rules about which rows count, the Measures people
certify), checks numbers, and lets AI agents work on the data while the values stay inside the
network. Terazu drafts from what the estate declares; a person certifies.

A secure agent inside the customer's network connects out to the sources and runs every read
there. AI clients and the Terazu assistant reach the data only through the Door: closed by
default, it gives a model names, types and counts, and no values.

Read next:

- [`docs/what-is-terazu.md`](docs/what-is-terazu.md): the product in one page
- [`docs/using-terazu.md`](docs/using-terazu.md): what to do first, step by step (start here to
  advise a user)
- [`docs/capabilities.md`](docs/capabilities.md): what is in the console
- [`docs/ai-access.md`](docs/ai-access.md): connecting AI clients over MCP

## Rules for agents working against a running install

- **Sign-in is on.** Every request needs a signed-in person or a key. An AI client uses its own
  AI-client key, made by an owner or admin in **Door › Agents and keys**. Never ask for or use the
  gateway token (`DATADEX_GATEWAY_TOKEN`): it stays on the control plane.
- **Data comes through the Door only.** The Door runs one SELECT at a time through the secure
  agent, in a read-only transaction, and one rule decides what comes back. A refusal says why and
  what is allowed. Do not try to work around it.
- **No model reads a classified column** (Restricted or above, or personal data the screening
  found and nobody has decided on). Nothing an agent sends opens one.
- **Every Door call is on the Door's Trail**, under the key that made it. Catalog calls are in the
  audit trail.
- **What an agent records is a draft.** A note (a rule, a finding, an accepted query) is used at
  once, marked as not confirmed, until a person confirms it.
- **The license is checked offline.** There is no phone-home.
