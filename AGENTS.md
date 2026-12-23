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
| `README.md` | Install guide: what to have, install, the trial and the license key, the sample company, the assistant, update, manage |
| `INSTALL-WITH-AN-AGENT.md` | Step-by-step instructions for a coding agent asked to install Terazu on the machine it works on |
| `.env.example` | Every setting, described. The first run of `install.sh` reads the registry and version from it and writes `.env` itself; nobody copies it by hand |
| `install.sh` | Writes `.env`, generates keys, asks at most for the model's API key and the license key (neither when `model.key` and `license.key` are beside it, or with no terminal), pulls the images, starts the stack, prints the first owner's link; also `--update`, `--sample`, `--sample-remove`, `--backup`, `--restore`, `--rotate-key`, `--support-bundle`, `--logs`, `--status`, `--start`, `--stop`, `--setup-link` |
| `docker-compose.yml` | The stack: PostgreSQL, the control plane, one secure agent |
| `docker-compose.*.yml` | Overlays `install.sh` adds: the assistant (on a fresh install), and when needed Vertex AI's key, a Claude Code token, HTTPS, a proxy's CA |
| `Caddyfile` | The HTTPS proxy's configuration |
| `agent-entrypoint.sh`, `sitecustomize.py` | Mounted into the containers by the compose file |
| `cosign.pub` | The public key that checks the images' signatures |
| `docs/` | What Terazu does and how to use it |
| `claude-code/` | Claude Code's managed settings, for a company that rolls Terazu out to its developers |
| `skills/` | A Claude Code skill that brings an existing data project into Terazu |
| `mcp/remote_mcp_stdio_bridge.py` | The bridge an MCP client (Claude Code, Codex) runs to reach Terazu's Door |

## What Terazu is

Terazu is for a company's data team. The team writes down what its data means (business things,
their tables, the joins between them, the rules about which rows count, the Measures people
certify), checks numbers, and lets AI agents work on the data while the values stay inside the
network. Terazu drafts from what the estate declares; a person certifies.

A secure agent inside the customer's network connects out to the sources and runs every read
there. AI clients and the Terazu assistant reach the data only through the Door: at its default
level, Names and counts, it gives a model names, types and counts, and no values. A workspace owner
chooses among four levels.

Read next:

- [`docs/what-is-terazu.md`](docs/what-is-terazu.md): the product in one page
- [`docs/using-terazu.md`](docs/using-terazu.md): what to do first, step by step (start here to
  advise a user)
- [`docs/the-sample-company.md`](docs/the-sample-company.md): Meridian Retail, a made-up company
  to try Terazu on
- [`docs/the-assistant-chat.md`](docs/the-assistant-chat.md): what a person meets in the
  assistant's chat
- [`docs/capabilities.md`](docs/capabilities.md): what is in the console
- [`docs/ai-access.md`](docs/ai-access.md): connecting AI clients over MCP
- [`docs/working-rules-for-ai-clients.md`](docs/working-rules-for-ai-clients.md): standing rules
  for an AI client that works through the Door

## Asked to install Terazu?

Follow [`INSTALL-WITH-AN-AGENT.md`](INSTALL-WITH-AN-AGENT.md) from top to bottom. No key passes
through the chat: the person saves the license key and the model's API key in files, and you never
open `.env`, `license.key` or `model.key`.

## Rules for agents working against a running install

- **Sign-in is on.** Every request needs a signed-in person or a key. An AI client uses its own
  AI-client key, made by an owner or admin in **Door › Agents and keys**. Never ask for or use the
  gateway token (`DATADEX_GATEWAY_TOKEN`): it stays on the control plane.
- **Data comes through the Door only.** The Door runs one SELECT at a time through the secure
  agent, in a read-only transaction, and one rule decides what comes back. A refusal says why and
  what is allowed. Do not try to work around it.
- **No model reads a classified column** (Restricted or above, or personal data the screening
  found and nobody has decided on). Nothing an agent sends opens one.
- **Every call through the Door is on the Door's Trail**, catalog lookups included, under the key that
  made it.
- **What an agent records is a draft.** A note (a rule, a finding, an accepted query) is used at
  once, marked as not confirmed, until a person confirms it.
- **The license is checked offline.** There is no phone-home. Without a license key an install
  runs a 14-day trial; after it, the assistant, the Door's calls and runs are refused with one
  sentence until a key from Ontos Research is added.
- **Follow the working rules.** An AI client working through the Door follows
  [`docs/working-rules-for-ai-clients.md`](docs/working-rules-for-ai-clients.md).
