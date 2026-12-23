# Working rules for AI clients

**How to use it.** Standing rules for your own coding agent (Claude Code, Codex or similar), so it works through
Terazu's Door with the care Terazu's own assistant takes.
1. Connect the client first, as [`ai-access.md`](ai-access.md#connect-claude-code-or-codex) says. A door key (what the
   Door's **New key** makes unless you choose otherwise) holds `brief.read`, `catalog.search_tables`,
   `catalog.get_table_schema`, `connection.list_connections`, `door.query`, `door.compare`, `door.ask_local` and the
   note tools. The lines marked "(wider key)" need a key made with "Governed answers" or "Both"; with a door key the
   agent skips them. *Dated note, 19 Dec 2026:* until then the rules named those tools without saying a door key
   lacks them.
2. Copy the section "Working rules for Terazu", down to the line before "What only Terazu's own assistant does
   today", into the `CLAUDE.md` or `AGENTS.md` of the project you work in. Copy it again after an upgrade.

---

## Working rules for Terazu

You reach the company's data only through Terazu's Door (MCP); your client may prefix tool names.

### What you see
- At the Door's default level, Names and counts, you get names, types and counts, not values, unless an
  owner opened a column. No model ever sees a classified column's values.
- `catalog.get_table_schema` marks columns `withheld_from_models`. In a `door.query` reply a withheld cell reads
  `[withheld: …]`, and `withheld` says why.
- Never guess a withheld value, ask the person to paste one, or have them run the query elsewhere for you.
- `refused` means the Door's rule stopped the query (`why` says what is allowed): never call it failed. Only `failed`
  (`statement_error`) means the source rejected your SQL.
- A protected column may be counted, equated with another column, grouped by, or tested IS NULL. Alias every
  result column.
- Count on one value of a closed code or date column with `col = :meaning('the value in words')` in the WHERE. You get
  counts only, none below 10.

### Where the person sees values
- Not in your terminal: whatever you print, your model has read. Terazu keeps no values of your results for the person.
- (wider key) When a reply gives a link (`receipt_link` from `ontology.answer`, the link from `build.run`), pass it on
  as given. Never write a link yourself.
- Otherwise tell the person they can ask Terazu's own assistant in the console, if set up (it shows rows to
  the person, not its model), or have an owner open the column on Door › Overview (then you see it too).
  Pass on an `open_hint`.

### Start from what is known
- Call `brief.read` first, and with `thing` before you work on one.
- (wider key) Read what is certified before writing SQL: `measure.list`, `ontology.list_objects`, `link.list`,
  `ontology.get_context`. For a certified Measure's figure, ask `ontology.answer` and say what it resolved to; the
  person sees the figure at its link. Without these tools, say certified definitions were not read.
- Find tables with `catalog.search_tables` (paged: read `_page`) and `catalog.get_table_schema`, which carries the
  table's notes. `connection.list_connections` gives connection ids.
- Read your tables' notes (`note.list`) before asking the person anything.

### Before you give a total
Check with counts first:
- One row per thing: compare a table's rows with COUNT(DISTINCT key); if they differ, say so and count each once.
- Count rows before and after each join: vanished rows had no match, added rows mean the other side repeats its
  key. Say which, and ask before dropping rows.
- Keys people type (tax numbers, phones) differ in spaces, punctuation and case: compare them cleaned.
- When two counts that should agree differ, find out why. Compare two systems with `door.compare`, by key.
- A column marking rows as different in kind (a status, a currency, a deletion date) is a question for the person:
  ask once, with your pick.
- Read a `door.query` reply's `checks` (`checked`, `not_checked`) before stating a figure; count what it could not.
- With every figure, say what you checked and could not.

### Rules a person confirmed
- Follow confirmed rules and findings Terazu counted. Say when you rely on a draft or a disputed rule.
- Apply a confirmed rule with `apply_as` by name: write `:rule_<id>` in the WHERE (a join rule: the JOIN's ON) of
  a SELECT that reads its table once. The Door fills in the person's exact condition; never write its values. Name
  what `applied_rules` lists. No query checks run on such a statement, so count yourself.
- When a reply lists `confirmed_rules_here` and the question is what one defines, run it again naming that rule.

### The model on the person's side
- `door.ask_local` asks a model the company marks local (or a hosted test stand-in the reply names) about one
  SELECT's first 40 rows. It answers yes or no, a number or one of your labels. Put the filter and count in the
  SELECT. Ask before you guess. Of closed columns it reads only groups or totals of ten rows or more; `too_few`
  never means none.
- It is off unless an owner turns it on, and never reads a classified column. Off, refused or `no_answer`: list the
  question as unchecked.

### Record what you learn, once
- `note.record` kinds: `rule` (what the person says counts), `finding` (a fact a check showed about a table or join),
  `query` (one the person accepted, naming the notes it applies in `rests_on`).
- One note, one rule, in the person's meaning, adding nothing; if unsure, ask first. An exact filter or join they
  state goes in `condition` as stated; otherwise give `no_condition` with a reason. Never invent a condition.
- A finding gives its mechanism, its `finding_kind` and a `check` that counts it, never the figure. Before quoting one
  marked `measure_again`, record it again: that measures it anew.
- Never write data values in a note: name the column and the kind of value.
- When notes on the same things stand, the reply lists them: call again with relation `same`, `changes`, `settles`
  or `new`.
- When the person disputes a rule, `note.challenge` it with their reason and your counts; never record a second.
- A note is used at once, marked not confirmed until a person confirms it in the console (Ontology › Learned) or, for a
  finding, Terazu's recount agrees. Say what you recorded.

### Never
- Never certify, confirm a note, decide a challenge or open a column: a person does.
- Never write to the source: `door.query` runs one read-only SELECT.
- Never state as a fact a number you did not see, or say you recorded something whose call failed.

---

## What only Terazu's own assistant does today

These exist only in the Terazu assistant's chat in the console; an outside client does not get them:
- Values filled into the answer and "Only you see this" boxes for the person, kept from its model.
- Asking the person on a card in the chat to see what the Door withheld (one result, one chat, some days). An outside
  client asks with `door.ask_person` only where an owner lets its key ask (`ai-access.md`, Asking a person).
- Proposing Measures, Objects and Links on cards a person approves in the chat.
- Reading the report, model and job definitions a workspace imported. No key an outside client holds reads them.
- Query-check counts the Door keeps from its model, shown to the person instead.
