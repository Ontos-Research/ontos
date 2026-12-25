# Connecting AI clients (MCP)

Claude Code, Codex and other MCP clients reach a running Terazu through one door, the **Door**:
the remote MCP endpoint `/api/v1/mcp` on the control plane. Each client holds an **AI-client key**
of its own and no database password. Your data stays inside your network; the Door decides what
comes back.

## How the Door works

- **One SELECT at a time.** The client sends a SELECT. The secure agent runs it inside your
  network, in a read-only transaction that is rolled back, and one rule decides what comes back.
- **You choose what the model gets.** At the default level, **Names and counts**, the client's model gets
  table and column names, types and counts, and no values. A workspace owner chooses among four levels on
  **Door › Overview** (at Names only, no counts either; at Open, every column that isn't classified), and
  can open a column or a table.
- **A filter on a value.** On a closed column that holds short codes or dates, the client can count by a
  value it names by meaning (`:meaning('cancelled')`) or writes. Terazu matches it on your side and gives
  back counts only, and none below 10. So a client can learn that a code it guessed exists and how many
  rows hold it; at most 6 new guesses a day go to one code column. On any other closed column such a
  filter is refused.
- **No model reads a classified column** (Restricted or above, or personal data the screening
  found and nobody has decided on). It can't be opened.
- **The key opens the Door and nothing else.** Every other route refuses it, and each refusal is
  in the audit trail.
- **Everything is recorded.** Every call through the Door is on **Door › Trail**, catalog lookups
  included. Making, using and revoking a key are in the audit trail.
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

The client runs the stdio bridge on the developer's machine. It needs Python 3 and `curl`.

The lines to run are on **Door › Agents and keys › Set up a client on a developer's machine**. They hold no key, and
they stay there for any key that works. A developer who may not see the keys types the first 16 characters of the one
they were given.

First run the box **First, on the developer's machine**. It makes a folder only you can read, downloads the bridge from
your own Terazu and checks it against the SHA-256 the console shows, then asks for the key and writes it to a file of
its own, named by the key's first characters. The key is never on a command line. The bridge is also in this repository
at `mcp/remote_mcp_stdio_bridge.py`.

Then run your client's line from the box **Claude Code and Codex**. It reads like this, with your key's first characters
in place of `ddx_ai_EXAMPLE12`:

```bash
claude mcp add terazu --env DATADEX_REMOTE_MCP_URL='https://<your Terazu address>/api/v1/mcp' --env DATADEX_REMOTE_MCP_API_KEY_FILE="$HOME/.config/terazu/ai-client-key-ddx_ai_EXAMPLE12" -- python3 "$HOME/.config/terazu/remote_mcp_stdio_bridge.py"
codex mcp add terazu --env DATADEX_REMOTE_MCP_URL='https://<your Terazu address>/api/v1/mcp' --env DATADEX_REMOTE_MCP_API_KEY_FILE="$HOME/.config/terazu/ai-client-key-ddx_ai_EXAMPLE12" -- python3 "$HOME/.config/terazu/remote_mcp_stdio_bridge.py"
```

The name comes first, then each setting, then `--` and the bridge. Claude Code adds the server for the folder you run
the line in; put `--scope user` after `terazu` to have it in every folder.

A second key, for another workspace or another Terazu, has its own file and changes nothing for the first client. To
replace a key, run the first box for the new one, remove the server (`claude mcp remove terazu`) and run the new line.

Use an `https` address for Terazu where you can. On a plain `http` address the SHA-256 check only guards against a
broken download.

**Behind a company proxy:** if the machine sends web traffic through a proxy (`HTTP_PROXY`, `HTTPS_PROXY`), the
client's call to Terazu must not go through it, or it comes back as `HTTP 407`. When Terazu is on the same machine,
use `http://127.0.0.1:<port>/api/v1/mcp`: the bridge reaches that address directly. For any other address, add the
Door's host to `NO_PROXY` and `no_proxy` (`--env NO_PROXY=<host> --env no_proxy=<host>` in the `claude mcp add` line).
The first box's download goes straight to Terazu by itself.

**https with your company's own CA:** on a Mac `curl` trusts the keychain and Python does not. When the bridge's calls
fail with `CERTIFICATE_VERIFY_FAILED`, add `--env SSL_CERT_FILE=<the CA's PEM file>` to the client's line.

Other MCP clients use the **Claude Desktop-style config** box: a server that runs
`python3 <bridge>` with `DATADEX_REMOTE_MCP_URL` and `DATADEX_REMOTE_MCP_API_KEY_FILE` in its
environment.

The bridge reads:

- `DATADEX_REMOTE_MCP_URL`: the Door (default `http://127.0.0.1:8080/api/v1/mcp`);
- the key from the file named by `DATADEX_REMOTE_MCP_API_KEY_FILE`, which is then its only source. The file must be
  a plain file that only you can read (mode 600); the bridge refuses a link, an empty file, or a file others can
  read, and says how to fix it. With no file named, it reads `DATADEX_REMOTE_MCP_API_KEY`, as before, else the only
  key on the machine: the file the first box wrote in `~/.config/terazu/`, or an older `~/.config/ontos/ai-client-key`.
  With several keys it refuses rather than guess;
- `DATADEX_REMOTE_MCP_TIMEOUT`: seconds to wait for a reply (default 900).

The bridge refuses every redirect, so the key is never sent to another address.

For a managed setup, `claude-code/` in this repository holds an example `managed-mcp.json` and `managed-settings.json`.
Put your Terazu's address in the first, and the bridge at the path it names. It names no key file: each developer runs
the first box, and the bridge finds the key that box wrote. Install the bridge of version 0.2.0 or
later: one before 0.1.78 doesn't look there, and one before 0.2.0 passes on a link without its address.

With a second key on the machine the bridge refuses every call and names both by their first characters, since the key
decides the workspace. To say which one to use, the developer runs this line, with that key's first characters (the ones
the console shows) in place of `FIRST_CHARACTERS`:

```bash
(umask 077; f="$HOME/.config/terazu/use"; rm -f "$f"; printf '%s\n' 'FIRST_CHARACTERS' > "$f")
```

The file holds no secret. After a key is replaced, the same line names the new one; or delete the old key's file.

`claude mcp list` then shows `terazu`. The client's first Door call shows on **Door › Trail**.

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
| `door.compare` | Two SELECTs, on one or two connections, compared by key on your side: how many keys are on one side only, and how many differ. |
| `door.ask_local` | One answer from the local model, in a fixed form: yes or no, a number, or one of your labels. Off until an owner or admin turns the local model on. |
| `note.record`, `note.list`, `note.challenge` | Record a note, read the notes, and propose a change to a rule. |
| `brief.read` | The workspace's briefing. |

Each tool's description says what it allows, so the client reads the rule before it asks. A
refusal says why and what is allowed.

**The person always gets the figures.** When a `door.query` or `door.compare` reply keeps values from the client, or is
refused because of protected values, it carries `result_link`. Open it signed in and Terazu runs the query then, under your
own role: the result, its SQL and what was checked, with a warning when a total adds values that don't belong together
(cents beside whole amounts), where the local model is on. It opens for 7 days, for people whose role reads data; the
client's key can't open it, and the result is never kept.

## Check by hand

The endpoint speaks JSON-RPC over HTTP POST, so `curl` works. Use the box **Direct remote HTTP test**, on the same page
as the others: it lists the tools, and it gives `curl` the key on standard input, from the key's file, never on the
command line.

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
