# Connect a source

What Terazu needs to read your database: a login that can only read, and the exact statements that make one. Terazu
never writes to a source. A person adds the connection in **Estate › Connections**; the secure agent, inside your
network, is the only part that connects.

**Test connection** then says two things on the connection's row: that the login works, and whether it could write. Give
Terazu a login that can't. A connection can also be set to refuse a login that can write (its menu, **Refuse a login
that can write**).

Three rights, asked for separately:

1. **Read the tables.** Names, columns and keys, the samples and counts a person asks for, and the queries behind answers.
2. **Read the code.** The text of views, procedures and functions, for lineage and for what a table means.
3. **Read past queries** (optional). Which tables and joins people use. Off until a person turns it on for the connection.

## PostgreSQL

Supported: PostgreSQL 12 and newer.

```sql
CREATE ROLE terazu_reader LOGIN PASSWORD '<password>';
GRANT CONNECT ON DATABASE warehouse TO terazu_reader;

-- 1. For each schema Terazu should read (tables, views and materialized views):
GRANT USAGE ON SCHEMA sales TO terazu_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA sales TO terazu_reader;
-- New tables too. Run it as the role that creates them, or name that role with FOR ROLE:
ALTER DEFAULT PRIVILEGES IN SCHEMA sales GRANT SELECT ON TABLES TO terazu_reader;

-- 2. Nothing more: a function's text is readable by every login that can use its schema.

-- 3. Optional, past queries. The extension needs shared_preload_libraries = 'pg_stat_statements' and a restart:
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
GRANT pg_read_all_stats TO terazu_reader;
```

- On PostgreSQL 14 and older every login may create tables in the schema `public`, so the test says this login can
  write. `REVOKE CREATE ON SCHEMA public FROM PUBLIC;` takes that away from everyone.
- To insist on TLS, use the connection string: `postgresql://user:password@host:5432/warehouse?sslmode=verify-full`.

## Oracle

Supported: Oracle Database 19c and newer. Fill in the service name (not a SID), or give a connection string such as
`host:1521/SERVICE`.

```sql
CREATE USER terazu_reader IDENTIFIED BY "<password>";
GRANT CREATE SESSION TO terazu_reader;

-- 1. For each table, view and materialized view Terazu should read. READ, unlike SELECT, can't lock rows:
GRANT READ ON sales.orders TO terazu_reader;

-- 2. Views come with their own grant. For the text of a procedure, function or package body, without the right to run it:
GRANT DEBUG ON sales.load_orders TO terazu_reader;

-- 3. Optional, past queries (statements and how often they ran, never who ran them):
GRANT SELECT ON sys.v_$sql TO terazu_reader;
```

To write step 1 for a whole schema, run this as a DBA and run what it prints:

```sql
SELECT 'GRANT READ ON "' || owner || '"."' || object_name || '" TO terazu_reader;'
FROM all_objects WHERE owner = 'SALES' AND object_type IN ('TABLE', 'VIEW') ORDER BY object_name;
```

- Don't grant `EXECUTE` on code: such code runs with its owner's rights, and the test then can't say the login only reads.
- Terazu never reads AWR or `DBA_HIST_*`, which Oracle licenses apart.
- Terazu doesn't sample an Oracle database by itself: it is often the system a business runs on. A person starts it.

## SQL Server

Supported: SQL Server 2022, where every check here was run. 2017 and 2019 should work and haven't been tried; nor has Azure SQL Database.

```sql
CREATE LOGIN terazu_reader WITH PASSWORD = '<password>';
USE warehouse;
CREATE USER terazu_reader FOR LOGIN terazu_reader;

-- 1. Every table and view in the database (or one schema: GRANT SELECT ON SCHEMA::sales TO terazu_reader):
ALTER ROLE db_datareader ADD MEMBER terazu_reader;

-- 2. The code of views, procedures and functions, without the right to run it:
GRANT VIEW DEFINITION TO terazu_reader;

-- 3. Optional, past queries (the plan cache):
USE master;
GRANT VIEW SERVER STATE TO terazu_reader;
```

- The connection is encrypted, and by default the server's certificate isn't checked. To check it, use the ODBC connection string
  with `Encrypt=yes;TrustServerCertificate=no`.
- SQL Server has no read-only session, so Terazu runs each read in a transaction it always rolls back. The login is the guarantee.
- The text of a module made `WITH ENCRYPTION` can't be read; Terazu says which. Without `VIEW DEFINITION`, SQL Server doesn't list
  procedures to the login at all; Terazu says that too.
- A `sql_variant` column comes as its bytes, marked `sql_variant`: cast it in the query to read it. `geography`, `geometry` and
  `hierarchyid` come as their bytes.
- SQL Server Agent's jobs aren't read from the server yet.

## BigQuery

Supported. The service account needs:

- **BigQuery Job User** (`roles/bigquery.jobUser`) on the project.
- **BigQuery Data Viewer** (`roles/bigquery.dataViewer`) on each dataset Terazu reads.
- For past queries, **BigQuery Resource Viewer** (`roles/bigquery.resourceViewer`) on the project. With them Terazu reads the
  project's load and copy jobs and its failed jobs of the last 45 days, so it can say what fills a table, why a run failed and
  whether it can run again. Of an error message it keeps the kind of error, its numbers and table names, never the text.

## Informatica Cloud

Not a database: Terazu reads its mappings, taskflows, runs and logs, never rows. Make a user of its own in Informatica (**Administrator › Users**, a native
user), with a role that only views:

- **Data Integration:** view mappings, mapping tasks, the other tasks and taskflows.
- **Administrator:** view connections, connectors, schedules, secure agents and their groups, projects and folders.
- **Monitor:** view job results and logs.
- **Asset export.** Terazu reads a mapping's steps from an export, which changes nothing. Without it, it reads everything else and says so.

Tried with exactly these on an Informatica trial of December 2026. The connection asks for the login address of your region, the user and its password.
Terazu changes nothing in Informatica and starts nothing.

## Signing in

A database user name and password, or BigQuery's service account key. Kerberos, Windows sign-in, Oracle wallets and
cloud identities are not supported yet: a login of its own, limited as above, is the way in.
