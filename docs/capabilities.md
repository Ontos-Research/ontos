# What is in the console

What a running Terazu offers, by where it sits in the console. The console opens at `/operator`.

## Home

The first screen: the question box, with three jobs to start from (**Find out why a number is off**,
**Compare two systems**, **See what a change affects**), what AI clients may see, what Terazu found
per system, and what waits on you (**Needs you**). With nothing connected it opens on **Connect a source**. After a first discovery it offers the **Head start**.

## Estate: your sources

- **Connections.** One per source, each assigned to a secure agent. Supported databases: BigQuery,
  PostgreSQL, Oracle and SQL Server 2022 ([a read-only login for each](connect-a-source.md)). Apache Airflow
  and Informatica Cloud (IDMC) are read for lineage, Informatica's mappings step by step. Each database has
  **Test**, **Discover**, **Query history** (off until an owner or admin turns it on) and
  **AI client SQL** (off until a person who manages connections turns it on).
- **Import model, packages or reports.** Power BI or Analysis Services tabular models, SSIS
  packages and Cognos Framework Manager models, read as files. Metadata only, never rows.
- **Catalog.** Every table, view, procedure, report and query pattern Terazu read, with search,
  its columns, its owner, its lineage, a preview, and a table's or column's classification (Top
  Secret, Secret, Restricted, Public).
- **Screening.** Terazu looks for personal data by fixed rules, never a model: by column name at
  discovery, and by value inside the secure agent on the rows it samples. Only the kind found and
  how many values matched leave the agent.

## Ontology: what the data means

- **Objects.** One row per business thing, bound to the tables that hold it, with **Needs you**
  (each thing's one decision, the most-read first), **Certified** and **All**. Links between Objects
  say how they join. An Object's page holds the other words people use for it; **More views** finds
  words in your sources or imports a data dictionary.
- **Measures.** What a number counts or totals, which rows it keeps, its breakdowns and its date.
  A person certifies a Measure; a certified Measure is what answers are served from.
- **Learned.** Every rule, finding and accepted query that people and agents recorded, drafts and
  confirmed, with **Confirm**, **Edit** and **Remove**. A finding can be measured again.

## Door: AI access

- **Overview.** The level (Names only, Names and counts, which is the default, Approved columns, or
  Open), each saying what leaves and what doesn't; the columns people asked for; which columns and
  tables are open to the hosted model; what is allowed in a chat or for some days, with **Stop**; the
  meanings people chose for a value; which closed columns only hold labels; stored code shown whole;
  canaries, made-up values an owner plants to see whether they leave; the local model; and where AI
  clients may run SQL.
- **Agents and keys.** Make an AI-client key per developer or agent, see when it was last used,
  revoke it.
- **Trail.** Every call through the Door, newest first: who asked, what came back, and why it was
  answered, withheld or refused. Owners and admins read each call whole; everyone else sees it masked.
  An owner can also ask **Did this value leave?**.

## The chat

Where the Terazu assistant is set up (one workspace per install), the Chat is the assistant, for
editors, admins and owners: see [`the-assistant-chat.md`](the-assistant-chat.md). For a viewer, and in every
other workspace, the Chat says why it isn't open there. Ask it what reads a table or a column, or what a
change to it breaks: it follows views, stored code, ETL steps, models and reports, and says where Terazu's
record stops. Ask it why two numbers don't match: it proves each cause and shows you what it is worth. Ask why
a BigQuery or Informatica load failed: it gives the cause and whether running it again is safe, not safe, or can't be told.

## Settings

- **Workspace:** your account, the workspace picker, **New workspace**, the fiscal year, the
  time zone, and whether Settings shows **Reports** (NDMO's figures on the catalog; off unless turned on).
- **Access:** members and roles, invites, sign-in links, single sign-on (OIDC), SCIM provisioning,
  the sign-in policy, the certification policy.
- **Assistant:** the model provider, model and key; what the model may see from each source.
- **Usage, Agents, Audit, Feedback, Appearance.** The audit trail is a hash chain; owners and
  admins download it and an access review, and can stream it to a SIEM.

## AI clients

Claude Code, Codex or any MCP client reach the same Door with an AI-client key. When the Door keeps
values from the client, its reply carries a link: the person opens it signed in and sees the result. See
[`ai-access.md`](ai-access.md), with standing rules for such an agent in
[`working-rules-for-ai-clients.md`](working-rules-for-ai-clients.md).
