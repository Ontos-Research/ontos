# Using Terazu: the first steps

From a fresh install to the first answer in the Terazu assistant's chat, then what to do next.
Install first ([`README.md`](../README.md)). Several steps are a **workspace owner's** act; the
first owner, who made their account from the setup link, owns every workspace.

To try the assistant before you connect a database of your own, load the sample company, Meridian
Retail, a made-up retailer: `./install.sh --sample`. It does steps 1 and 2 below for the sample.
What it holds and five first questions: [`the-sample-company.md`](the-sample-company.md).

## Roles

- An **owner** or **admin** runs the workspace.
- An **editor** connects sources, drafts and certifies.
- A **viewer** reads and asks.

Invite people in **Settings › Access › Invite**.

## 1. Connect a source

1. **Check the agent.** The install enrolled its bundled agent. **Settings › Agents** lists it; it
   is live when it was seen in the last minute.
2. **Add the connection.** In **Estate › Connections › New connection**, pick the type, fill in the
   fields and the **Agent** that reaches the source. Use a read-only login ([the statements that make
   one](connect-a-source.md)). **Test** (beside
   **Create connection**) tries the details before you save; a saved connection is tested again
   from its row's menu (**⋯**).
3. **Discover it.** The Door reads only tables Terazu has catalogued, so a connection that was
   never discovered gives an agent nothing to read. When discovery is done, its tables are under
   **Estate › Catalog**.

After the first discovery, Home offers a **Head start**: Terazu drafts a starting set of business
things (Objects) from what the estate declares, in the background. It is optional; **Not now**
leaves it for later (Ontology › Objects starts it again).

## 2. Allow AI client SQL on the connection

In **Estate › Connections**, open the connection's row menu (**⋯**) and choose **Turn AI client SQL
on**; the row's chip then reads **AI client SQL on**. Without it, every Door call on that connection is refused, the assistant's
included. A person who manages connections (owners, admins and editors) may switch it.

## 3. Choose the assistant's model

A fresh install includes the Terazu assistant. It serves the workspace the install made
(`default`) and waits until that workspace has a model it can use. If you gave the installer a
model's API key, that model is already chosen. Otherwise choose the provider and the model in
**Settings › Assistant**, with its API key where the provider needs one, and save.
Saving is enough: the assistant starts within seconds, with no `.env` edit and no second installer
run. The README's [The Terazu assistant](../README.md#the-terazu-assistant) lists the providers.

Then, in that workspace, the Chat is the assistant. Its chats are under **Your chats** in the left
menu; **+** starts a new one.

## 4. Ask

Ask a question about your data. What happens:

- The assistant finds the tables and sends its queries through the Door. At the Door's
  default level, Names and counts, its model gets names, types and counts, and no values.
- The rows the Door kept from the model show to you alone, in a box marked **Only you see this**.
  The assistant can place their values in its answer without seeing them; your page fills them in.
- The answer comes first. A badge says **Certified figure** or **Draft figure**. What it checked,
  what it could not check and the SQL are folded under **How I got this**.
- When it needs to see a value to decide what to do next, it asks you on a card:

  | Choice | What it means | Who may choose it |
  |---|---|---|
  | **Allow this result once** | The assistant gets this one result. | You, in your own chat, if your role may read rows |
  | **Allow for this chat** | The columns named are allowed for the rest of this chat. | The same people |
  | **Allow for me for 7 days** | At the level Approved columns only; the owner sets the days. The assistant may read the columns in your own chats until then. | The same people |
  | **Open to AI clients for good** | The columns are open to every AI client, in every chat, until an owner closes them on Door › Overview. A second step names the columns. | A workspace owner only |
  | **Refuse** | The assistant gets nothing and won't ask again for these columns in this chat. | The same people as "once" |

  Nothing in the chat opens a classified column: no model reads one.
- What the assistant learns (a rule, a finding, a query you accepted) is used at once. The answer ends
  with one line, such as "Recorded 1 rule and 3 findings", that opens to each with **Edit** and
  **Remove**. A card asks for a **Confirm** only for a rule that filters on values the assistant isn't
  given. All of it is on **Ontology › Learned**.

Two questions it has a tool of its own for:

- **"The report says one number and the finance pack another. Why?"** It reads the code behind both, rebuilds one from the
  source tables and changes one rule at a time until it is the other. You see what each cause is worth; its model
  gets no amount. Both numbers must be in a table or a view, with their code imported. Use Claude Sonnet or a larger
  model for this one: a small model tends to stop at likely causes.
- **"Why did this load fail, and can I run it again?"** For BigQuery and Informatica Cloud: the cause, the rows that
  stayed, and safe, not safe or can't tell, with why. For Informatica, "safe" is given for loads into BigQuery, SQL
  Server, Oracle and ODBC databases; other connectors mostly read can't tell.

You can type while it works: the message waits in a queue. **Stop** or **Escape** stops it.

What a person meets in the chat, in full: [`the-assistant-chat.md`](the-assistant-chat.md).

## 5. Make it last: certify

The first answers are drafts. What makes the next answer a certified one:

1. **Objects.** In **Ontology › Objects › Needs you**, each business thing has one decision
   waiting (create, merge, certify), the most-read first.
2. **Measures.** In **Ontology › Measures**, define what a number counts or totals and which rows
   it keeps, then certify it. An answer from a certified Measure carries its receipt: the figure,
   the Measure, the period, who certified it and the SQL.
3. **Rules.** Confirm the rules on **Ontology › Learned**. A confirmed rule with a condition is
   applied by name at the Door, even on columns the Door keeps closed, without a model seeing its
   values.

## 6. Open what is safe to open

On **Door › Overview** a workspace owner chooses the level (Names only, Names and counts, Approved
columns or Open), and can open a column or a whole table to the hosted model. **Columns that only hold labels › Measure columns** counts which closed columns hold
only a few labels (a status, a type) and suggests them; nothing opens by itself. A classified
column can't be opened. Every change is in the audit trail.

## 7. Other AI clients

Developers can use Claude Code, Codex or another MCP client against the same Door, each with an
AI-client key of their own: see [`ai-access.md`](ai-access.md). Give such an agent the rules in
[`working-rules-for-ai-clients.md`](working-rules-for-ai-clients.md).

## A first week

1. Install, connect one real source, and discover it.
2. Take the Head start, or skip it.
3. Allow AI client SQL on that source and choose the assistant's model.
4. Pick the one number your team argues about most. Ask it, check how the assistant got it, and
   certify the Measure that answers it.
5. Ask it again. An answer from the certified Measure carries a **Certified figure** badge and its
   receipt.
