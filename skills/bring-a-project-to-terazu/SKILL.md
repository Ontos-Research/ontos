---
name: bring-a-project-to-terazu
description: Carry what an existing data project knows (its SQL, dbt models, notebooks, docs and report files) into Terazu's shared record as draft notes, through the Door, so the team and every later agent can reuse it. Use when the person asks to bring, migrate, move, import or translate a project into Terazu, or runs /bring-a-project-to-terazu in a project folder while Claude Code is connected to Terazu.
---

# Bring a project to Terazu

You are in a person's existing data project. Read what it knows (which tables it uses, how it joins them, which rows
count, the data problems it works around, the queries it trusts) and record that in Terazu as draft notes on the
catalogued tables, through Terazu's Door (the MCP server, named `terazu` in the install guide's command; a client
added before 19 Dec 2026 may name it `ontos`). A person then confirms each note in Terazu's console. Nothing you record is confirmed until they do.

Claude Code shows the Door's tools with a prefix (for example `mcp__terazu__` before the name). The names below are the
Door's own. Use only these tools, with the arguments their schemas list. If a tool below is not in your list, your key
was not given it: say so in one sentence and go on without it, or stop where a step needs it.

The project's name: the one the person gave when they ran this, else the project folder's name. Call it PROJECT below.

## Hard rules

- Nothing is confirmed or certified by you. You never confirm a note, decide a challenge, certify an Object, a Link or
  a Measure, or open a column. A person does, in the console.
- No values, secrets, emails or personal data in a note: counts and names only. Name the column and the kind of value
  ("the cancelled code"), never the value. The one place a value may stand is a rule's `condition`, copied exactly as
  the project writes it (that is how Terazu keeps a rule's codes); never a condition that holds a secret, an email, a
  person's name or id, or other personal data.
- Never write to the person's project files. Read them only. Write no report file either: the report goes in the chat.
- Stop and say so rather than guess. A table you cannot match, a condition you cannot copy exactly, a check you cannot
  run: say which and why, and record nothing about it.
- Keep the Door's refusals as they are. A refused call is not a failed one; never work around it, never ask the person
  to paste values, run the query elsewhere or open the whole Door, and never guess what was withheld.
- Safe to run twice: read what is already recorded before you record, and record nothing that is already there.

## 1. Check the connection

1. Call `brief.read` (no arguments). If the call fails or the tools are missing, stop: "Claude Code is not connected to
   Terazu: add the Door as `docs/ai-access.md` says where it connects Claude Code or Codex (it is in the folder Terazu
   was installed from; `claude mcp list` should show the server), then run this again."
2. Call `connection.list_connections`. Keep each connection's `id`, `name` and `type`. If there are none, stop: "Terazu
   has no connection yet, so there is nothing to match this project to: a workspace owner adds one in Estate ›
   Connections."
3. Call `catalog.search_tables` with each `connection_id` and no words. If no connection has a catalogued table, stop:
   "Terazu has not catalogued any tables yet: start discovery on the connection in Estate › Connections, then run this
   again."
4. For each connection with tables, run one `door.query` with `SELECT COUNT(*) AS row_count FROM <one of its
   catalogued tables>` and `purpose` "bring PROJECT to Terazu: check AI client SQL". A refusal with reason
   `connection_not_named` means AI client SQL is off there. If it is off on every connection, stop: "AI client SQL is
   off on every connection, so I can't check anything: a workspace owner turns it on in Estate › Connections (the
   connection's menu, Turn AI client SQL on)." If it is off on some, carry on with the others and say which.

## 2. Inventory the project, reading only

Find the files that say what the data means:
- SQL files; dbt `models/`, `sources` and `schema.yml` files, `dbt_project.yml`; notebooks (`.ipynb`); README files and
  other docs (`.md`, `.rst`, `.txt`); report and model definitions (Power BI or SSAS `.bim`, SSIS `.dtsx`, Cognos XML,
  LookML, Tableau and the like).

Never open:
- secrets: `.env` and `.env.*`, `profiles.yml`, anything named like credentials, secrets, tokens or keys, `.pem`,
  `.key`, `.p12`, `id_rsa`, cloud config folders (`.aws`, `.gcloud`, `.azure`);
- data: `.csv`, `.tsv`, `.parquet`, `.avro`, `.orc`, `.xlsx`, `.xls`, `.jsonl`, `.db`, `.sqlite`, `.gz`, `.zip`, dumps,
  dbt `seeds/`, any folder of exports or extracts;
- build output and tooling: `target/`, `logs/`, `dbt_packages/`, `node_modules/`, `.venv/`, `.git/`.

For a notebook, read its code and markdown cells only, never its outputs (they can hold rows):

```bash
python3 -c "import json,sys; [print(''.join(c.get('source',''))) for c in json.load(open(sys.argv[1])).get('cells',[]) if c.get('cell_type') in ('code','markdown')]" path/to/notebook.ipynb
```

If you cannot run it, skip the notebook and list it under "could not read".

From those files, list, each with its file and line:
- **Tables and columns** the project reads, with the schema or dataset it names. A dbt model stands for the table it
  builds; `ref()` and `source()` name tables.
- **Business definitions**: a filter that says which rows count as a business thing (a WHERE, a CASE that labels rows,
  a dbt model whose only job is a filter), a unit or currency rule, an exclusion written in a comment or a doc.
- **Joins and their keys**, and dbt tests that claim something about a key (`unique`, `not_null`, `relationships`).
- **Known data problems** written in comments or docs (duplicates, late rows, a column that changed meaning).
- **Trusted queries**: SQL the project treats as the right way to compute a figure (a final model, a query a doc calls
  the source of truth, a report's query).
- **Files the Door cannot take**: report and model definitions, and dbt `schema.yml` descriptions.

## 3. Match to Terazu's catalog

For each table the project reads:
1. Call `catalog.search_tables` with words of its name (and the `connection_id` when the project says which source).
   Page through `_page` until it says that is all.
2. A table matches when exactly one catalogued table has the same name in the same schema or dataset (letter case
   aside). Then call `catalog.get_table_schema` with its `table_name` and check the project's columns are there. Keep
   the columns marked `withheld_from_models` and the notes the schema carries.
3. Two or more candidates, a different schema, a missing column: it did not match. Ask the person only if one short
   question would settle it (all such questions in one batch, each with your pick); otherwise list it as not matched.

Never record anything about a table that did not match, nor about a column the schema does not list.

Then read what is already recorded on the matched tables: `note.list` with `tables` (all of them, paged with `offset`),
and again with `search` set to PROJECT, which puts an earlier run's notes first. Keep every live rule, finding and
query.

## 4. Check before recording

Run each check as one `door.query` on the matched table's connection, in that connection's SQL dialect, with every
result column aliased and `purpose` "bring PROJECT to Terazu: <what this checks>". Counts only: never select a column's
values.
- **A key the project treats as unique**: `COUNT(*)` against `COUNT(DISTINCT <key>)` on that table.
- **A join**: the rows on the left side with no match (`LEFT JOIN … WHERE <right key> IS NULL`, counted), and whether
  the right side repeats its key (as above).
- **A filter that defines a business thing**: the table's rows, and the rows the condition keeps.
- **A known problem**: a count that shows it (for example rows sharing a key that should not).
- **A trusted query**: `SELECT COUNT(*) AS row_count FROM (<the query>) AS q`, to see it runs. Do not fetch its rows.

What the Door withholds stays withheld:
- A refusal (`refused`, with `reason` and `why`) is the Door's rule, not an error. A written value compared with a
  closed column runs when that column holds short codes or dates, and gives a count, kept from you below 10; on any
  other closed column it is refused. List a refused or kept check as not checked, with its reason.
- If `door.ask_local` is in your tools, you may ask it once in its fixed form (yes_no, number or a label) before you
  give up on a value check. Off, refused or `no_answer`: list it as not checked.
- When a check needs a value you cannot see, say so in the report: the person can ask Terazu's own assistant in the
  console, which asks them on a card to see that one result, or a workspace owner can open that one column on Door ›
  Overview. Pass on a refusal's `open_hint`. Never ask for the whole Door to be opened.
- `failed` (`statement_error`) means the source rejected your SQL: read its words, correct it once, else list it.

## 5. Record as drafts

First show the person, in one message, what you would record: each rule, finding and query in one line with its file
and line, plus what you will not record and why. Ask once: "Record these as drafts in Terazu?" Record only what they
agree to, in their words if they change one.

Then record with `note.record`, at most six notes a call (`notes`), each one fact:
- Start every note's `text` with its source: "From PROJECT, <file> line <n>: ". Set `topic` to "brought from PROJECT"
  (80 characters at most). `text` stays under 600 characters, in plain words, with no value in it.
- **Rule** (`kind` rule), about the table or the column (`about`). When the project writes the condition exactly and it
  reads on its own over that table's catalogued columns, put it in `condition` exactly as written (drop only a table
  alias before a column), with `condition_role` filter or join and `condition_from` read, and tell the person to check
  it on the card. When it does not (it lives in a template, a macro, a variable or a subquery, or names a column the
  schema does not list), give `no_condition` with the reason and the file, never a completed or rewritten condition.
  Never invent one.
- **Finding** (`kind` finding): the mechanism (what happens, where, why), never the figure; `finding_kind` fact (how the
  data is built), fault (to be fixed) or event (one-off); and a `check` of one to four parts, each a `connection_id`
  and one SELECT that returns one count, with `amount` (a part's name or "a - b"). Terazu measures it at once. Record
  a known problem only if your count still shows it; one that counts zero goes in the report as no longer seen.
- **Query** (`kind` query): the trusted SELECT in `sql`, only once it ran through the Door in step 4, with the table
  names as the catalog has them (a dbt `ref()` or `source()` replaced by the matched name, nothing else changed), and
  `rests_on` naming the ids of the rules and findings it applies. A query that needs any other change is not recorded.

When a reply lists `candidates` (notes already standing on the same things), judge by meaning:
- `same`: call again with `relation` `{is: "same", to: <id>}`; nothing is saved. Count it as already there.
- `changes`: the project says something different from a standing rule. Record nothing; ask the person. If they say
  the project is right, `note.challenge` the standing note with their reason, in their meaning, and your counts.
- `new`: only when it is a different matter, with `differs` saying what differs in one phrase.

A refused note is not recorded: read why, correct it once (for example, words that repeat a value of the condition),
else list it. Never say you recorded something whose call failed.

## 6. Report to the person

Answer in the chat with one short table, then the next steps. Counts and names only.

| What | How many | Which |
|---|---|---|
| Recorded as drafts | rules, findings, queries | the notes, one line each |
| Already there | | the standing notes they match |
| Could not match | | the project's tables, and why |
| Could not check | | the check, and why (a refusal's reason, AI client SQL off, the local model off) |
| Could not read | | files skipped (notebooks you could not read, formats with no import) |

Then, in a few lines, what a person does now in Terazu's console:
- **Ontology › Learned** ("What Terazu has learned"): confirm, edit or remove each draft note. Until then every agent
  reads them as not confirmed.
- **Estate › Connections › Import model, packages or reports…**: a Power BI or SSAS model, SSIS packages, or a Cognos
  model and its reports. The Door takes no files.
- **Ontology › Objects › More views › Words**, "in a dictionary…": a dbt `schema.yml` or a data dictionary CSV, for the
  project's column descriptions.
- **Ontology › Objects**: make and certify the Objects for the matched tables. The Door can't create an Object, a Link
  or a Measure; Terazu's own assistant in the console can propose them on cards, and a Measure from a query once the
  person accepts it there.
- Report and model formats Terazu cannot import yet (LookML, Tableau and the like): name them. What you read in their
  SQL was handled like any other SQL above.
