# What is Terazu?

Terazu, by Ontos Research, keeps a company's own understanding of its data, checked by its people,
and lets AI work on that data without being handed it.

## Who it is for

The data team: its analysts, engineers and stewards. They use Terazu to write down what their
data means, to work out or check a number they were asked for, and to bring a new colleague up to
speed. Everyone uses the one console and may read all of what is written down. Roles decide who
changes it and who certifies it.

## What it keeps

- **Business things and where they live.** An Object is a business thing (a customer, an order, a
  store) bound to the tables that hold it. Links say how two things join.
- **Measures.** What a number means: what it counts or totals, which rows it keeps, its date.
  A person certifies a Measure, and what a person certified is what Terazu serves.
- **Rules and findings, recorded once.** What a person or an agent learns while working (which
  rows count, a check on a join, a query someone accepted) is kept as a note on the thing it is
  about. The next chat and every other agent start from it. A note is used at once, marked as not
  confirmed, until a person confirms it.

Terazu drafts from what the estate already declares: keys, views, stored procedures, query
history if you allow it, and the models you import (Power BI or Analysis Services, SSIS, Cognos).
Each draft says what it rests on. Nothing becomes shared truth until a person certifies it.

## How AI reaches the data: the Door

AI clients (Claude Code, Codex, your own agent) and the Terazu assistant reach your data only
through the Door, each with a key of its own and no database password.

- The client sends one SELECT at a time. The secure agent runs it inside your network, in a
  read-only transaction, and one rule decides what comes back.
- **You choose what a model gets.** At the Door's default level, Names and counts, a model gets table
  and column names, types and counts, and no values. A workspace owner chooses among four levels
  (Names only, Names and counts, Approved columns, Open), and can open a column or a table.
- **No model reads a classified column**, the Door's local model included. Owners and admins
  classify tables and columns; Terazu also screens for personal data by fixed rules, never a
  model, and a flagged column counts as Restricted until a person decides.
- **A person can see what the model cannot.** In the assistant's chat, the rows the Door kept
  from the model are shown to the person alone, and the assistant can place their values in its
  answer without seeing them. Another AI client gives its person a link that opens the result, signed in.
- **Every Door call is on the Trail**, with the key that made it, what was asked and why it was
  answered, withheld or refused. No cell value is kept there.

## Architecture in one paragraph

Two parts, both on your infrastructure. The **control plane** (the API and the console, with its
own PostgreSQL) holds what Terazu knows about your data: the catalog, the Objects and Measures,
the notes, the certifications and the audit trail. The **secure agent** runs next to your sources
(BigQuery, PostgreSQL, Oracle and SQL Server 2022), connects out to the control plane, and runs
every read where the data lives. The license is checked offline. Terazu sends no telemetry and
makes no update check; it calls a model only where you set one up.

## What it is not

- **Not an ETL platform.** It reads your pipelines to follow a figure back; it doesn't run or change
  them.
- **Not a tool for business users.** It is built for the data team.
- **Not an autonomous modeller.** Terazu proposes; people certify.

## Honest by design

Terazu prefers "I can't answer that, and here is why" over a confident guess. A question it can't
answer from what is certified says why in a line, with the fix it waits on. In the assistant's
chat, a badge on each answer says whether its figures are a **Certified figure** (a Measure a
person certified) or a **Draft figure** (a query no one has certified yet).
