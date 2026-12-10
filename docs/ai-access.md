# Connecting AI clients (MCP)

Claude Code, Codex and other MCP clients reach a running Terazu through one door, the **Door**:
the remote MCP endpoint `/api/v1/mcp` on the control plane. Each client holds an **AI-client key**
of its own and no database password. Your data stays inside your network; the Door decides what
comes back.

## How the Door works

- **One SELECT at a time.** The client sends a SELECT. The secure agent runs it inside your
  network, in a read-only transaction that is rolled back, and one rule decides what comes back.
- **Closed by default.** While the Door is closed, the client's model gets table and column names,
  types and counts, and no values. A workspace owner can open a column, a table or the whole Door
  on **Door › Overview**.
- **No model reads a classified column** (Restricted or above, or personal data the screening
  found and nobody has decided on). It can't be opened.
- **The key opens the Door and nothing else.** Every other route refuses it, and each refusal is
  in the audit trail.
- **Everything is recorded.** Every `door.query` and `door.ask_local` call is on **Door › Trail**;
  catalog calls are in the audit trail. Making, using and revoking a key are in the audit trail.
- **What a client records is a draft.** A client can record notes (a rule, a finding, a query you
  accepted). Each is used at once, marked as not confirmed, until a person confirms it.

## Before you connect a client

1. A source is connected and discovered (**Estate › Connections**). The Door reads only catalogued
   tables.
2. **AI client SQL** is on for that connection (its row's menu in Estate › Connections, **Turn AI client
   SQL on**). Without it, a
   Door call there is refused.

## Make a key

An owner or admin opens **Door › Agents and keys** and clicks **New key** (the same form is in
**Settings › Assistant › More settings**, under its own **New key**):

- **Client name:** one per developer or agent.
- **What the key opens:** the door (SQL through the Door's rule, the local model, names and types),
  governed answers (certified answers, Measures, context and building), or both.
- **Key expires after:** 30, 90 (the default) or 180 days, or a year.
- **Door address:** "Current API", "Local API" or "Custom". The address is always
  `<your Terazu address>/api/v1/mcp`.

Click **Create key**. The key starts with `ddx_ai_`. **Copy it now: Terazu does not show it
again.** The panel's **Test initialize**, **Test tools/list** and **Test connection list** check it
from the console.

## Connect Claude Code or Codex

The client runs the stdio bridge on the developer's machine. The bridge is in this repository at
`mcp/remote_mcp_stdio_bridge.py`. It needs Python 3 and nothing else.

Copy the command from the key panel's **Claude Code and Codex** box. It reads like this:

```bash
claude mcp add ontos -e DATADEX_REMOTE_MCP_URL='https://<your Terazu address>/api/v1/mcp' -e DATADEX_REMOTE_MCP_API_KEY='ddx_ai_…' -- python3 '/ABSOLUTE/PATH/TO/ontos/mcp/remote_mcp_stdio_bridge.py'
codex mcp add ontos --env DATADEX_REMOTE_MCP_URL='https://<your Terazu address>/api/v1/mcp' --env DATADEX_REMOTE_MCP_API_KEY='ddx_ai_…' -- python3 '/ABSOLUTE/PATH/TO/ontos/mcp/remote_mcp_stdio_bridge.py'
```

**Replace the path** with where the bridge is on that machine: in a clone of this repository, that
is `<clone>/mcp/remote_mcp_stdio_bridge.py`. The console can't know it, so it prints a placeholder.

The name comes first, then each setting, then `--` and the bridge. Add `--scope user` to have it in every folder, not
only the one you ran it in.

**Behind a company proxy:** if the machine sends web traffic through a proxy (`HTTP_PROXY`, `HTTPS_PROXY`), the
client's call to Terazu must not go through it, or it comes back as `HTTP 407`. When Terazu is on the same machine,
use `http://127.0.0.1:<port>/api/v1/mcp`: the bridge reaches that address directly. For any other address, add the
Door's host to `NO_PROXY` and `no_proxy` (`-e NO_PROXY=<host> -e no_proxy=<host>` in the `claude mcp add` line).

Other MCP clients use the **Claude Desktop-style config** box: a server that runs
`python3 <bridge>` with `DATADEX_REMOTE_MCP_URL` and `DATADEX_REMOTE_MCP_API_KEY` in its
environment.

The bridge reads:

- `DATADEX_REMOTE_MCP_URL`: the Door (default `http://127.0.0.1:8080/api/v1/mcp`);
- the key from `DATADEX_REMOTE_MCP_API_KEY`, else `DATADEX_API_KEY`, else the file named by
  `DATADEX_REMOTE_MCP_API_KEY_FILE`, else `~/.config/ontos/ai-client-key` (keep it mode 600);
- `DATADEX_REMOTE_MCP_TIMEOUT`: seconds to wait for a reply (default 900).

`claude mcp list` then shows `ontos`. The client's first Door call shows on **Door › Trail**.

Then give the agent its working rules: paste the section "Working rules for Terazu" from
[`working-rules-for-ai-clients.md`](working-rules-for-ai-clients.md) into the `CLAUDE.md` or
`AGENTS.md` of the project you work in, so it uses the Door with the care the Terazu assistant takes.

Never give anyone the gateway token (`DATADEX_GATEWAY_TOKEN` in `.env`). It stays on the control
plane; whoever holds it can act as any person.

## The tools a door key holds

| Tool | What it gives back |
|---|---|
| `connection.list_connections` | The connection ids the other tools need. |
| `catalog.search_tables` | Tables matching any word of a query, 20 a page. |
| `catalog.get_table_schema` | A table's columns and types, and which are withheld from models and why. |
| `door.query` | For one SELECT: the result's column names and types, its row count, and up to 200 rows, each cell as it is or withheld. |
| `door.ask_local` | One answer from the local model, in a fixed form: yes or no, a number, or one of your labels. Off until an owner or admin turns the local model on. |
| `note.record`, `note.list`, `note.challenge` | Record a note, read the notes, and propose a change to a rule. |
| `brief.read` | The workspace's briefing. |

Each tool's description says what it allows, so the client reads the rule before it asks. A
refusal says why and what is allowed.

## Check by hand

The endpoint speaks JSON-RPC over HTTP POST, so `curl` works:

```bash
curl -s https://<your Terazu address>/api/v1/mcp \
  -H 'Content-Type: application/json' \
  -H 'Authorization: Bearer ddx_ai_…' \
  -d '{"jsonrpc":"2.0","id":"1","method":"tools/list","params":{}}'
```

## What the Door does not do yet

The Door is built for an honest agent that may leak by mistake, not for a hostile one. Counts,
yes-or-no answers and labels can narrow down a value; an opened column gives its values; and
Terazu governs what it sends, not what a person copies out of the console into a chat. Classify
what must stay inside: Restricted or above, in **Estate › Catalog**.

## Asking a person: `door.ask_person` and `door.asked` (ADR 0115)

An AI client may ask a person in the workspace for what the Door keeps from it. Off for every key until a workspace
owner turns it on: Door › Agents and keys, the client's **More** menu, **Let it ask a person** (**Stop it asking a
person** turns it off). Two kinds:

- **measure** (`note_id`): a standing finding's check is measured by a person. The figure stays with the person (on the
  finding's card in Learned); the agent learns only that it was measured, and `note.list` gives the measurement's date
  with the figure withheld.
- **view** (`connection_id`, `sql`): an aggregate whose figures come from closed columns (SUM, AVG, MIN, MAX), given to
  the agent once if a person allows it, at most 50 rows. Never rows. A view that filters, groups, counts or orders on a
  closed column is refused with the reason and the offer of a measure; a classified column is never shown.

The person answers under **Waiting for you** on Door › Overview: **Measure for me** or **Allow once**, and **Refuse** in
the row's menu. The agent reads where its asks stand with `door.asked`, and collects a once-allowed result with
`door.asked {ask_id}`. At most 5 asks wait at once and 20 a day per key; an ask lapses after 7 days; a refusal is final;
revoking the key cancels its asks. Every ask and answer is in the audit trail, by names and counts.

## Bring an existing project into Terazu

The skill in [`skills/bring-a-project-to-terazu`](../skills/bring-a-project-to-terazu/SKILL.md) tells a connected client how to
read a project's own notes and queries and record what matches as drafts for a person to review. Copy the folder into
the client's skills folder (for Claude Code: `~/.claude/skills/`).
