# The sample company: Meridian Retail

For a person who has just installed Terazu and wants to try the assistant before connecting a database of their own.
One command loads a made-up company into the install; another takes it away. Written 5 Dec 2026.

## What it is

Meridian Retail is a made-up home-goods retailer. Every name, person and figure in it is invented: nothing in it is
your data or anyone's.

- Stores in Austria, Germany, Slovakia, Switzerland and Romania, three web shops, and a small wholesale arm.
- A **shop system** (schema `meridian_oltp`, 22 tables): the system of record, where orders, customers, stores and
  products live.
- A **warehouse** (schema `meridian_dw`, 28 tables), fed from the shop system by a nightly load. The load carries
  deliberate faults, as real ones do, so the two do not always agree. The load's code is stored as procedures.
- **Nine Cognos reports** and their model, which disagree with each other about figures such as the customer count.

In all, 50 tables and 1,432,347 rows. They sit in a database of their own, `meridian_sample`, in the install's own
PostgreSQL server (a little over 200 MB).

## Load it

On the machine where Terazu runs, next to `install.sh`:

```sh
./install.sh --sample
```

It asks nothing and says what it did, step by step. It is safe to run twice: a step already done is left as it is.
After an update, run it again to get that version's rows and notes.

- It makes the database and a login that can only read it; its password is kept only in the connections' sealed settings.
- It loads the 50 tables and checks every table's row count. A count that is off stops the load, names the table and
  removes what the load made.
- In the workspace the assistant serves, it adds two connections through the bundled secure agent, named so you see
  at once they are the sample: **Meridian Retail (sample): shop system** and **Meridian Retail (sample): warehouse**.
  Each has a System of the same name; the shop system is the system of record.
- It starts discovery of both, imports the Cognos files as **Meridian Retail (sample): reports**, and turns **AI client
  SQL** on for the two connections.
- No column is opened to a model and the Door's level is left as it is: the sample shows Terazu as a real estate would.

Discovery takes a minute or two. **Estate › Connections** shows it. Then open **Chat**.

## Remove it

```sh
./install.sh --sample-remove
```

It deletes the two connections with their catalog, as Delete in Connections does, and each sample System that nothing
else uses (the reports' System archives its imports, as Remove does). Then it drops the database and its login. It never
touches a database or a login it did not make. Notes and Objects anyone wrote about the sample are theirs and stay. They
then name tables that are gone: delete them in the console if you don't want them. The audit trail keeps what was done.

## Five first questions

Ask them in Chat, one at a time. Under each is what a good answer finds.

1. "The CRM lead says the customer base is 25,000. Look at the shop system's customers table and tell me what kinds of
   rows are in it before you give me a number."
   A good answer finds 391 merged, 36 test and 244 erased rows, which leaves 24,329 customers.
2. "How many orders are in the shop system's orders table, and how many in the warehouse's dw_fact_order?"
   60,843 against 61,260: the warehouse keeps 417 orders the source deleted.
3. "Check stg_order_lines: rows against distinct order lines."
   152,777 rows for 152,215 lines, 562 extra: 265 copies of a batch loaded twice, 297 later versions of a line.
4. "How many orders does dw_fact_order hold per channel?"
   POS 33,763, WEB 26,472 and WHS 1,025. At every level but Open the channel names show to you, in the box marked
   **Only you see this**, and not to the model.
5. "Is the shipping fee in the orders table in cents?"
   It was until 1 July 2025, and is in currency units since.

## The sample guide in Chat

While the sample is loaded, **Sample guide** by the Chat's message box opens a panel beside the conversation with these
five questions, one card each: the question (**Put it in the message box** fills the box and sends nothing), what a good
answer finds, the trap, what Terazu does there, and your own marks, **It got it** or **It missed it**. The assistant
never reads the guide: only a person signed in to the console is served it, and your marks stay in your browser. The
button is gone once the sample is removed. The guide's words live in the sample's `manifest.json`. While the sample is
loaded, Home shows up to three of these questions under its question box and **Open the sample guide**. The sample also
comes with a few notes its authors wrote about what its codes and columns mean. They are drafts until you confirm them
on the guide's card (**Confirm all**, or edit or remove each), and they don't say what is wrong with the data.

## When it doesn't work

- "Terazu isn't running here": start it with `./install.sh --start`, then run the command again.
- "Discovery couldn't start": the secure agent isn't live yet. Run `./install.sh --sample` again a minute later, or
  press **Discover** on the connection's row.
- "A database named meridian_sample is already on this server and this command didn't make it": the command changes
  nothing. Rename or remove that database yourself first.
- The command's log: `./install.sh --logs control-plane`.
