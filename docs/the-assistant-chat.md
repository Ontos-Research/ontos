# The Terazu assistant's chat

For a person who uses the Chat where the Terazu assistant is set up: one workspace per install, for editors, admins and
owners (for a viewer, and in any other workspace, the Chat says why it isn't open there). Setting it up: [The Terazu assistant](../README.md#the-terazu-assistant)
in the README. Written 5 Dec 2026, brought up to date on 28 Dec 2026.

## What the assistant can and cannot see

- It reaches your data only through the Door, with a key of its own. Every query it runs is on **Door › Trail**.
- At the Door's default level, **Names and counts**, it gets table and column names, types and counts. It gets a column's
  values only when the column is open to it: an owner opened it on **Door › Overview**, or you allowed it on a card
  (below). At **Names only** it gets no counts, and no card is offered. At **Open** it gets the values of every column
  that isn't classified.
- It can filter on a value it can't see by naming what it means ("web orders", "March 2026"). Terazu finds the stored
  value on your side, gives the assistant counts only, and never a count below 10. When Terazu isn't sure which value was
  meant, it asks you.
- **No model ever reads a classified column** (Restricted or above, or personal data the screening found that nobody
  has decided on), the Door's local model included. Nothing in the chat can open one.
- Where an owner turned on the local model, the assistant may ask it a question about rows it cannot see. The rows stay
  on your side and only a yes or no, a number or one of a few labels comes back. While it is off, the assistant is not
  offered it; a change takes effect at your next message.
- It reads the rules and findings recorded in the workspace. A rule's condition reaches it with stand-ins for its values.
- **While no table is catalogued** (a new workspace, or one that was reset) a line above the message box says so. **Read N sources**
  reads which tables and columns there are; an owner, an admin or an editor has the button. You can also ask the assistant to do it.

## "Only you see this" and values filled in for you

- When the assistant runs a query, the rows the Door kept from it run for you too. They show in a box marked **Only you
  see this**, closed to one line with its row count; **Show data** opens it. A box headed **Result** holds values the
  assistant was given too.
- A column classified Restricted or above shows in the box only to owners and admins; anyone else sees it masked.
- **Values in the answer.** The assistant can put a value it cannot see into its answer. Your page fills it in from
  the same rows; the model never gets it. Hover over a filled value: "Only you see this value. The assistant placed it
  here without seeing it." A value that can't be filled shows "(not available)" and why, or the mask, or
  **Run again for me** when the rows are no longer held (they are kept for 60 minutes, and not across a restart).
- If you copy a filled answer and paste it back into the chat, the model gets the value as your own words.
- **Values checked.** When the assistant totals or averages a column it can't see, a model on your side can look at a
  small sample of the values first. The box then says what stood out, or "Values checked", or why it couldn't check. That
  needs the Door's local model, set on **Door › Overview**.
- **Ask about these rows**, on a box, opens a side chat with your Door's own model about the rows in it. It shows when an
  owner turned that model on, and says which model answers. Nothing there goes to the assistant unless you press **Send a
  note to the assistant**, and Terazu checks the note for values from the rows first.

**Taking a result with you.** An opened box has three quiet buttons on its top line. **Copy** puts its rows on your
clipboard with the column names, ready to paste into a spreadsheet. **Download** saves them as a CSV file named from
what the step was for and today's date. **Chart** shows the same rows as bars (names against numbers) or a line (dates
or periods against numbers); **Table** brings the table back. Chart is there only when the rows fit one of those
shapes and are few enough to read. All three use the rows your page already holds: nothing of them goes to the server
or the model. A box that holds fewer rows than the result had says so on the button ("Copy the 500 rows held"). A
column your role may not read stays empty in a copy or a file. Each copy and download goes on the audit trail first,
saying only how it left and how many rows, never a value or a column's name; if that record can't be written, nothing
is copied or saved. A line runs in time order whatever order the rows came in, as long as every date or period can be
read one way: 2025-03-15, 2025-03, 2025-3, 3/2025, Mar 2025, 15 March 2025, Q1 2025, 2025-W05 or a year. Where that would
be a guess (01/02/2025, Mar 25, a month's name in another language), the line keeps the result's own order. A period with
no row leaves a gap.

A number the source could not work out (0 divided by 0) reads "not a number", and one past every limit reads "infinity".
A copy and a file hold those words, a chart leaves a gap, and neither is ever shown as 0.

In a copy or a file, text that starts with =, +, - or @ gets a single quote in front, so a spreadsheet shows it and does
not run it as a formula. A phone number written "+43 660" gets it too: take it off if you load the file into another
system. If your spreadsheet splits a CSV file at semicolons, as many European ones do, open the file through its import and
choose the comma, or use **Copy**: otherwise text after a semicolon can land in a cell of its own without that quote.

## Reading an answer

- The answer comes first: its words and its figures, with nothing over them. While the assistant works you see its steps; when the
  answer is there they fold under it. A step you opened stays open. What it checked, what it could not check and the SQL, in its own
  words, are under **How I got this**.
- **A line with a coloured edge right under the answer is a warning about its figures**, and is never folded away: rows a join
  dropped, rows a total counts more than once, values two tables write differently, values that can mislead a total (different scales,
  for example), or that a hosted test stand-in was asked in place of your own model.
- **What needs you comes next**: a request to see data, a phrase to choose a meaning for ("(waits on your choice below)" stands where
  its figure will be), a rule to confirm.
- An answer can hold a **chart** of a result (**Show as table** turns it into the table), a **comparison** of two systems
  side by side, and **questions to pick from**: once the answer is finished, choose, then **Send my answers**, which sends your choices as your own
  message.
- A badge says where the figures come from: **Certified figure** (a Measure a person certified, with its receipt in the
  answer), **Draft figure** (a query the assistant wrote in this chat, which no one has certified) or **Certified and
  draft figures** (both in one answer: only the figures on the receipt are certified).
- **Show the steps** holds everything the assistant did, in order, one line each. **Show details** on a query's line opens your rows,
  what the model got, the query checks, and the query and its reply as they were sent.
  "Ran for you only" means the Door refused the query for the model but ran it for you; opened, one sentence says what
  the Door kept from the model, and **Why** shows the Door's own words to the model.

## When it asks to see data: the permission card

The assistant is told to ask only when it needs a value to decide what to do next; to show you a value, it has it
filled in (above).

| Choice | What it means | Who may choose it |
|---|---|---|
| **Allow this result once** | The assistant gets this one result. | You, in your own chat, if your role may read rows (by default editors, admins and owners) |
| **Allow for this chat** | The columns named are open to the assistant for the rest of this chat. It ends when the chat is deleted, when you or an owner or admin stops it, and for a column the moment it is classified. Not offered for a request that reads a whole table. | The same people |
| **Allow for me for 7 days** | Only at the level **Approved columns**, and the owner sets the number of days. The assistant may read the named columns in your own chats until then, or until you or an owner stops it (**Door › Overview › Allowed for some days**). | The same people |
| **Open to AI clients for good** | The columns are open to every AI client, in every chat, until an owner closes them on Door › Overview. A second step names the columns; only **Yes, open them for good** opens them. | A workspace owner only |
| **Refuse** | The assistant gets nothing and won't ask again for these columns in this chat. | The same people as "once" |

- **Several requests waiting** show as one card: **The same for all** first, a choice on each line, one button. A line
  left without a choice keeps waiting.
- **The assistant is told once**, when nothing else in the chat waits. **Tell it now** sends what you decided so far.
  Your decisions show in the chat as small lines, not as messages you typed.
- **What this chat holds** shows above the message box ("Allowed for this chat: …") with **Stop**.
  **Door › Overview › Allowed in chats** lists every chat's; an owner or admin can stop any of them there.
- **When it doesn't ask.** Some models end an answer with "I would need those columns opened" and make no card. When
  an answer ends without its figure, the chat shows one line above the message box: "The Door kept these from the
  assistant: …", naming the columns it kept back in this chat. **Let it see them for this chat** allows them for this
  chat only and asks the assistant to go on; **Not now** hides the line. Nothing is allowed until you press, and a
  classified column is never offered.

## Stopping it, and queueing a message

- **Type while it works.** Your message waits in a queue above the message box and is sent when the assistant is
  done, in order. **Remove** takes one out. A reload of the page keeps the queue.
- **Stop it** with the Stop button, or with **Escape** while the Chat is on screen (not while a menu, a dialog or
  another field has the key). Stopping pauses the queue: "Paused because you stopped it. Nothing is sent until you say
  so." **Send now**, or any new message, sends what waits, in order.
- **Up arrow** in an empty message box brings back your last message; press it again to go further back, **Down** to
  come forward.
- If a turn ends with no reply, **Ask it to go on** sends one short message to continue.
- While the made-up sample company is loaded, a **Sample guide** button by the message box opens a panel beside the
  chat with five questions to try and what a good answer finds; the assistant never reads it
  ([`the-sample-company.md`](the-sample-company.md)).
- **Your chats** on a phone or a narrow window: where the list beside the pages is hidden, **Your chats** at the top of
  the chat opens it in a panel, with **New chat**. The model's own name shows by the message box; its full name is on
  the control's tooltip.

- You can ask it to **scan a connection's catalog** when tables are missing: it starts the scan if your role may manage
  connections, and says who can otherwise.

## What it records

The assistant records the rules, findings and accepted queries it learns, and uses them at once. The answer ends with one
line, such as "Recorded 1 rule and 3 findings", that opens to each with **Edit** and **Remove**. A finding can be what one row of a
table is ("One row per order in orders") or how two tables join: Terazu counted it again itself, or says it is the assistant's own
count, and nobody has confirmed it. **Remove** takes it back, and it isn't recorded again. A card asks you to
**Confirm** only a rule that filters on values the assistant isn't given, since Terazu applies such a rule by name once a
person confirms it. You can also ask the assistant to remove a note: a draft it recorded in the same chat goes at once,
any other comes to you as a card, **Withdraw it** or **Keep it**. A rule keeps the exact condition you stated, such as a
code or a date. When the assistant built the condition from data it read in this chat because you asked for the rule,
the card says so: check it before you confirm. When it changes its own unconfirmed draft in the same chat, the draft is
edited. Any other change is a challenge with the condition it proposes; **Use the new one** or **Both are right** confirms
it. A disagreement raised elsewhere shows no card in your chat: the line under the answer says it is open, and you decide it on
**Ontology › Learned**.

## In your terminal

The same assistant runs in a project's folder on your own machine. **Settings › Workspace › Your terminals** has the lines that
set it up. `terazu connect` shows a code and opens the console; check that the page shows the same code and your machine's name,
and press **Connect**. If someone sent you such a link, press **Refuse**. There is a box for macOS and Linux and one for Windows
PowerShell. Both make `terazu` work in new windows and say what they changed. A Windows PC needs no Python, no administrator and no
internet: what is missing comes from your own Terazu.

**Behind your company's web proxy** there is nothing to set: `terazu` goes straight to Terazu first, and through the proxy only when that
fails. If the address starts with `http` and only the proxy reaches it, `terazu connect` tells you that the proxy can read what passes.

| You type | You get |
|---|---|
| `terazu` | this folder's chat: the latest one, or a new one |
| `terazu new` | a new chat in this folder |
| `terazu chats` | your chats, to open one |
| `terazu update` | the version your Terazu serves, when it is another one |
| `terazu --plain` | the same chat line by line, without the full screen |
| `/` | the commands: a new chat, another chat, this one in the browser, how the answer was reached |
| Ctrl-B | your chats: this folder's, other folders', the browser's |
| Ctrl-O | an answer's steps |
| Esc | stops the answer, or leaves a question for later |
| Ctrl-C | copies what is selected; else clears the box; twice, leaves |

A line with a small arrow opens in place, by a click or with Tab and Enter: the steps with their rows, what was recorded, what you
let the assistant see, and what waits for your choice (two versions of a note, what a phrase means, a request to see data, a rule).
In a table the arrows move, Enter shows one row whole, and Ctrl-C copies it for a spreadsheet. The up arrow brings back what this
chat was asked. Certifying stays in the browser.

The chat takes the whole window and leaves nothing behind in it when you go. Text you select with the mouse is copied. If your
terminal keeps the mouse to itself, hold Shift (Option on a Mac) while you select.

The chat also shows in the console, under **Folders**, with a dot while a terminal has it open. Only you see it. Go on with it on
either side: what you ask on one shows on the other.

Values the assistant may not see are filled in on your machine, under **Only you see this**. They are printed only to a terminal:
when the output goes to a file or to another program, the line says to open the chat. If you let another AI tool run `terazu`,
that tool's model can read what is shown.

**The key of your connection** is in your system's own store: the macOS Keychain, Windows Credential Manager, or a Linux desktop's
keyring. On a machine you reach over SSH, and where there is no store, it is in a file only you can open, and `terazu connect` says so. On
a Mac, macOS asks you when `terazu` starts. Press **Always Allow** to be asked only once, or **Allow** to be asked every
time, which also stops other programs on that Mac from reading the key unasked. A program that runs as you can still get at it with some effort, above all on Windows and Linux, where the store doesn't
ask. So the connection ends after 7 days without use, or 90 days at most, and every read is on the audit trail with your machine's name.
**Settings › Workspace › Your terminals** says when each one ends, and ends it at once. If a connection ended, run `terazu connect`.

**To remove it all:** run `terazu disconnect`, then delete the program and what it keeps.

| | Delete | On your PATH |
|---|---|---|
| Windows | `%LOCALAPPDATA%\Programs\Terazu` (its Python is in it), `%LOCALAPPDATA%\terazu`, `%USERPROFILE%\.config\terazu` | the entry ending in `Programs\Terazu`, under **Edit environment variables for your account** |
| macOS | `~/.local/bin/terazu`, `~/Library/Caches/terazu`, `~/.config/terazu` | the line ending in `# terazu` in `~/.zshrc` or `~/.bash_profile` |
| Linux | `~/.local/bin/terazu`, `~/.cache/terazu`, `~/.config/terazu` | the line ending in `# terazu` in `~/.bashrc` or `~/.zshrc` |

**A workspace owner can turn private figures off in terminals:** **Settings › Access › Terminals**. The chat then still works, and each
private figure shows in the browser only.

Terazu learns the folder's name and your machine's name, never the full path, and reads none of your files.
