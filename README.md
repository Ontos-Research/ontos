# Terazu

Terazu, by Ontos Research. Until 4 Dec 2026 the product was named Ontos. The name you read
changed. This repository, the images, the settings (`ONTOS_*`), file names and commands keep
`ontos`, so an existing install keeps working.

Terazu is for a company's data team. It helps the team write down what its data means, check a
number, and let AI agents work on the data while the values stay inside your network. It runs
on your own Linux machine as two parts:

- the **control plane**: the API and the console, with its own PostgreSQL database;
- the **secure agent**: it connects out to your sources and runs every read there.

AI clients and the Terazu assistant reach your data only through **the Door**. At its default
level, Names and counts, a model gets table and column names, types and counts, and no values. A
workspace owner chooses among four levels on **Door › Overview**. A column classified Restricted or
above is read by no model. Every call is on the Door's Trail.

## Read more

- [`docs/what-is-terazu.md`](docs/what-is-terazu.md): the product in one page
- [`docs/using-terazu.md`](docs/using-terazu.md): what to do first, step by step
- [`docs/connect-a-source.md`](docs/connect-a-source.md): a read-only login for each supported database
- [`docs/the-sample-company.md`](docs/the-sample-company.md): Meridian Retail, a made-up company
  to try Terazu on, and five first questions
- [`docs/the-assistant-chat.md`](docs/the-assistant-chat.md): what a person meets in the
  assistant's chat
- [`docs/capabilities.md`](docs/capabilities.md): what is in the console
- [`docs/ai-access.md`](docs/ai-access.md): connect Claude Code, Codex or another MCP client
- [`docs/working-rules-for-ai-clients.md`](docs/working-rules-for-ai-clients.md): standing rules
  for your own coding agent when it works through the Door
- [`INSTALL-WITH-AN-AGENT.md`](INSTALL-WITH-AN-AGENT.md): hand it to a coding agent and it installs
  Terazu for you

Looking at this repository with an AI assistant? Point it at [`AGENTS.md`](AGENTS.md).

## What to have

- **A Linux machine with Docker and its compose plugin**, on an Intel or AMD processor (x86-64).
  Version 0.3.3's images are built for Linux on Intel and AMD processors only: on an ARM Linux machine or
  a Mac with Apple Silicon the installer says so and stops before it downloads anything.
  A starting size, not yet measured on a client: 4 vCPU, 8 GB of memory, 50 GB of disk.
- **`git` and `curl`** on that machine. Only `./install.sh --rotate-key` also needs `python3`.
- **Network:** the machine must reach the image registry `ghcr.io`, Docker Hub (for
  `pgvector/pgvector:pg16`), your data sources (the agent connects out to them) and your model's
  endpoint.
- **A model's API key, if you have one** (optional). Any provider the assistant works with: OpenAI,
  DeepSeek, Groq, Gemini, or Claude with an Anthropic API key. Without one, choose the model later
  in the console. Ollama, your own endpoint and Claude on Vertex AI are chosen there too.
- **A license key from Ontos Research, if you have one** (optional). Without one, Terazu runs a
  14-day trial.
- **A read-only login** for each source you will connect.

## Install

**1. Check that the images come from Ontos Research (optional).** They are public and signed with
[cosign](https://docs.sigstore.dev/). `cosign.pub` is in this repository; no registry login is
needed:

```bash
cosign verify --key cosign.pub ghcr.io/ontos-research/ontos/control-plane:0.3.3
cosign verify --key cosign.pub ghcr.io/ontos-research/ontos/secure-agent:0.3.3
```

**2. Get the kit:**

```bash
git clone https://github.com/ontos-research/ontos.git terazu
cd terazu
```

**3. Run the installer:**

```bash
./install.sh
```

You make no `.env` by hand. The installer writes it (mode 600), takes the registry and the image
version from `.env.example`, and generates every secret.

### What it asks

At a terminal it asks at most two things, each hidden as you type:

1. **The model's API key** for the assistant, any provider. Blank: choose a model later in
   **Settings › Assistant**. It tells the provider from the key's shape where that is certain
   (`sk-ant-`: Anthropic; `sk-proj-` or `sk-svcacct-`: OpenAI; `gsk_`: Groq; `AIza`: Gemini). A
   plain `sk-` key is OpenAI's or DeepSeek's, so then it asks which provider the key is for. A
   Claude sign-in token is refused: Terazu never uses one.
2. **The license key** from Ontos Research. Blank starts the 14-day trial. It checks the key's
   shape and asks again if it isn't one.

To be asked nothing, save each key as one line in a file next to `install.sh` before you run it:
`model.key` and `license.key`. Without a terminal (piped, or run by a script) it asks nothing either:
with no license key it goes on and starts the trial.

### What it does

1. finds Docker and its compose plugin;
2. writes `.env` with the database password, the secrets key and the gateway token it generates;
3. saves the license key in `.env`, or says in one line that Terazu runs the 14-day trial and how to
   add a key later;
4. if you gave a model key, checks that the model's host answers (a warning, never a stop);
5. pulls the images, starts PostgreSQL, the control plane, one secure agent and the assistant's
   container, and waits for the control plane to be healthy;
6. checks that the agent can reach the model's host, and Google's sign-in and the BigQuery API when
   the install names Google, and prints the `.env` lines that fix a failure. This check never stops
   the install;
7. prints the console's address, a one-time link to make the first owner's account, and the
   commands to manage the stack. While the install has no connection yet, it offers the sample
   company.

The first run downloads the images and takes several minutes. It worked when the output has the
line `Control plane healthy.` and a block that starts `✅ Terazu is up`.

### From the link to the first screen

1. **Open the setup link** the installer printed. It works once, for 24 hours. Make your account:
   it owns every workspace on this install. Until it is used, nobody else can make an account.
2. **The console** is at `http://<this-host>:8080/operator`. With nothing connected yet, Home opens
   on **Connect a source**. [`docs/using-terazu.md`](docs/using-terazu.md) has the next steps, or
   load the [sample company](#the-sample-company) first.

When Terazu answers on this machine only (`DATADEX_BIND=127.0.0.1`), the link starts with
`http://localhost:<port>` and opens in a browser on this machine. Otherwise it uses this machine's
own name (`hostname -f`), which your browser may not know: the installer then prints the same link
for a browser on this machine (`On this machine: http://localhost:<port>/?setup=…`). If neither
opens, put your address for this machine in place of the host. To have Terazu's links use that
address, set `DATADEX_PUBLIC_URL` in `.env` (for example `https://terazu.company.com`) and run
`./install.sh --update`. When the install had no model key, the line under the link says so: "No
model yet: after signing in, choose one in Settings › Assistant (the chat waits until you do)." To
make a new link (the last one stops working):

```bash
./install.sh --setup-link
```

Everyone else joins by invite: **Settings › Access › Invite** makes a one-time link, valid 7 days,
for one email and one role. Terazu sends no email: you pass the link on. Single sign-on (any OIDC
provider) and SCIM provisioning are set up in **Settings › Access**.

### Security

- Every API request needs a signed-in person, a service-account key, an AI-client key, an agent
  token or the gateway token. No request names a person by a header alone.
- A sign-in ends after 8 hours unused and 7 days after it began. Ten wrong passwords lock that
  email for 15 minutes.
- A person can add an authenticator app. An owner of every workspace can require one for every
  password account.
- Prefer an internal network or your VPN. If you expose Terazu, put it behind HTTPS (below).
- Connection settings, model keys and sign-in secrets are stored encrypted with
  `DATADEX_SECRETS_KEY` from `.env`. Keep a copy of `.env` where you keep secrets.

## On a Mac

**Not with version 0.3.3:** its images are built for Linux on Intel and AMD processors, so `./install.sh`
stops on a Mac with Apple Silicon and says so. Use a Linux machine with an Intel or AMD processor. The rest
of this section is for a version whose images are built for arm64 too.

For trying Terazu on your own Mac, not for a server. It needs:

- a Mac with Apple Silicon (M1 or later);
- Docker Desktop, installed and running (the installer says so if it isn't);
- this folder somewhere under your home folder: Docker Desktop shares only `/Users`, `/Volumes`,
  `/private`, `/tmp` and `/var/folders` with its containers unless you add another folder in its
  Settings › Resources › File sharing.

Then run `./install.sh` in this folder, as on Linux. Docker Desktop pulls the build made for the
Mac's processor.

The setup link and the console's address use `localhost`, which opens in the Mac's own browser:
`http://localhost:8080/operator`. A first install on a Mac answers on that Mac only
(`DATADEX_BIND=127.0.0.1` in `.env`), because a laptop moves between networks. To let others on your
network open it, set `DATADEX_BIND=0.0.0.0` in `.env` and run `./install.sh --update`.

**The one difference you meet.** Inside the containers, `127.0.0.1` and `localhost` are the
container itself, not your Mac. A model or a database running on the Mac itself is at
`host.docker.internal`:

```
# in .env, for Ollama on the Mac (then ./install.sh --update)
DATADEX_OLLAMA_URL=http://host.docker.internal:11434/v1/chat/completions
```

and a connection to a database on the Mac names `host.docker.internal` as its host.

`./install.sh --rotate-key` writes the new key with `python3`: on a Mac without Apple's command line
tools, run `xcode-select --install` first. The install itself needs no `python3`.

## The license: the trial and a key

Without a license key, a new install works fully for 14 days from its first start. The
**Connections** page says how many days are left, and in the last 3 days a warning under the
header says so too.

To get a key, contact Ontos Research: https://terazu.pages.dev/contact

To add a key, save it as `license.key` next to `install.sh` and run:

```bash
./install.sh --update
```

The installer reads `license.key` only while `.env` holds no key. To replace a key `.env` already
holds, put the new one in `.env` as `ONTOS_LICENSE=<key>` and run `./install.sh --update`.

The license is checked offline, at start and while running. Nothing is sent anywhere to check it.

| State | What happens |
|---|---|
| trial (no key, the first 14 days) | full operation |
| trial ended (no key, after the 14 days) | Terazu starts, people sign in and read; the assistant's turns, every AI client's call through the Door, and runs are refused with one sentence that names the day the trial ended |
| valid key | full operation |
| expired 14 days or less | runs, and warns you to renew |
| expired more than 14 days | runs read-only: existing data reads, new runs are blocked |
| no key, on an install that ever had one or held a workspace before the trial existed | the control plane will not start |
| a key that can't be verified | the control plane will not start |

A key always wins over the trial. The trial never comes back once a key was in place or the 14
days are over. Check the state at any time: `curl http://<host>:8080/api/v1/license`.

## The sample company

To try Terazu before you connect a database of your own, load Meridian Retail, a made-up
home-goods retailer. Every name, person and figure in it is invented.

```bash
./install.sh --sample          # load it
./install.sh --sample-remove   # take it away again
```

`--sample` asks nothing and is safe to run twice. It makes a database of its own, with a login
that can only read it, in the install's PostgreSQL server. In the workspace the assistant serves it
adds two connections, **Meridian Retail (sample): shop system** and **Meridian Retail (sample):
warehouse**, starts their discovery, imports their Cognos reports and turns AI client SQL on for
both. No column is opened and the Door's level is left as it is. Discovery takes a minute or two; then open **Chat**.

`--sample-remove` deletes the two connections with their catalog and drops the database and its
login. Notes anyone wrote about the sample stay. What it holds and five first questions:
[`docs/the-sample-company.md`](docs/the-sample-company.md).

## The Terazu assistant

The Terazu assistant is the console's Chat working as an agent. It reaches your data only through
the Door, with a key of its own. It shows a result's rows to you alone, and can place their values
in its answer without seeing them. When it needs to see columns the Door withholds, it asks you on
a card: this result once, for this chat, for you for some days (at the level Approved columns), or,
for a workspace owner, for good after a second step. It never reads a classified column. It records
what it learns as notes, which are used at once and which a person can confirm, edit or remove.
What a person meets in it: [`docs/the-assistant-chat.md`](docs/the-assistant-chat.md).

A fresh install includes it. It serves one workspace per install, the one the install made
(`default`), for its editors, admins and owners. For a viewer, and in every other workspace, the Chat says
why it isn't open there.

### Its model

The assistant works with the model the workspace chooses in **Settings › Assistant**, with that
provider's API key or your own endpoint:

- OpenAI, DeepSeek, Groq or Gemini;
- Claude, with an Anthropic API key (`sk-ant-…`); Opus 5.6 needs 30-day data retention at Anthropic, so an account with
  zero data retention may be refused it (Sonnet 5.6 and the 5.5 models don't need it);
- Claude on Vertex AI (below);
- Ollama, or your own OpenAI-compatible endpoint.

If you gave the installer a model's API key, that model is already chosen. Otherwise the assistant
waits, quietly, until a model it can use is saved there. Saving one starts it within seconds, and
changing it later restarts it by itself: no edit of `.env` and no second run of the installer.

A subscription login is never used: Claude Code without an API key, and the Codex CLI, leave the
assistant off and the Chat says why. The assistant works only by calling tools, so a model that
can't call tools is named in the Chat as the reason. How well it answers hard questions depends on
the model you choose.

Claude it calls itself. For every other provider its calls go through the control plane, and the
provider's key never leaves it. Those calls count
against the workspace's daily allowance (**Settings › Usage**).

`ONTOS_ASSISTANT_MODELS` in `.env` is optional: more models the chat offers, the first the
default. For Claude they replace the workspace's model (for example
`claude-sonnet-5-6,claude-haiku-5-5`); for any other provider they follow it.

### What runs

One more container, `assistant`, from the control plane's image. It holds none of the control
plane's secrets (no database address, no secrets key) and publishes no port. The install makes its
AI-client key (shown as "Terazu assistant" under **Door › Agents and keys**; its stored name,
`ontos-assistant`, is under **Technical details**). Every call it makes is on the Trail like any AI client's. On Claude it calls the model itself, so it needs the same
egress as the control plane's model calls; the proxy settings in `.env` apply to it.

If it is off, the Chat says why in a line above the earlier chat, and its log says the same:

```bash
./install.sh --logs assistant
```

To turn it off, blank `ONTOS_ASSISTANT_WORKSPACE` in `.env` and run `./install.sh --update`.

Before it can read your data, a person connects a source and allows AI client SQL on it (see
[`docs/using-terazu.md`](docs/using-terazu.md)), or loads the sample company.

### In a terminal

People who work in a terminal can use the assistant there: `terazu` in a project's folder. The same chat shows in the browser, live.
Nothing is installed on the server for it. Each person sets up their own machine (Linux, macOS or Windows) from
**Settings › Workspace › Your terminals**, with files your own Terazu serves. A Windows PC needs no Python, no administrator and no internet
for it. On Linux and macOS it needs Python 3.9 or later.

- **What a terminal shows:** what the same person sees in the browser, private figures included, marked "Only you see this". An owner can
  keep those in the browser only: **Settings › Access › Terminals**.
- **The key of a connection** is in the person's own key store (macOS Keychain, Windows Credential Manager, a Linux desktop's keyring),
  else in a file only they can open. No store stops every program that runs as that person. So a connection ends after 7 days
  without use, or 90 days at most, and each read of private figures is on the audit trail with the machine's name.
- **In `.env`:** `DATADEX_CLI_CONNECT_DAYS` (default and most 90; 0 turns terminals off and ends the ones there are) and
  `DATADEX_CLI_IDLE_DAYS` (default 7; 0: no such end).
- **If your company blocks programs in people's own folders** on Windows: allow those signed by the Python Software Foundation, and
  `terazu.cmd`, in `%LOCALAPPDATA%\Programs\Terazu`.

- **Behind a web proxy** there is nothing to set: the set-up lines and `terazu` go straight to Terazu first, and through the proxy only when
  that fails.

More: [the assistant's chat](docs/the-assistant-chat.md#in-your-terminal).

### Claude on Vertex AI

If your organization buys Claude through Google Cloud:

1. **Set up the model in Google Cloud.** Enable the Claude model in **Vertex AI › Model Garden**
   for your project, and give a service account the **Vertex AI User** role
   (`roles/aiplatform.user`).
2. **Give Terazu the service account's key.** Either save the JSON key as
   `google_service_account.json` next to `install.sh` and run `./install.sh --update`, or paste it
   in **Settings › Assistant**. On Google Cloud itself (a VM with a service account, or GKE with
   Workload Identity) no key is needed. In `.env`, `ANTHROPIC_VERTEX_PROJECT_ID` names the project
   (blank: the key's own) and `CLOUD_ML_REGION` the region (blank: `global`).
3. **In Settings › Assistant, choose Claude on Vertex AI (Google Cloud)** and the model.

The machine needs HTTPS egress to `aiplatform.googleapis.com` (or your region's) and
`oauth2.googleapis.com`.

## Installing with a coding agent

Hand [`INSTALL-WITH-AN-AGENT.md`](INSTALL-WITH-AN-AGENT.md) to Claude Code, Codex or a similar
agent, and it installs Terazu on the machine it works on, step by step. No key passes through the
chat: you save the license key and the model's API key in `license.key` and `model.key` yourself,
and the agent never opens them.

## Connecting your data

The bundled agent reaches sources on the same network as this machine. Add a connection in
**Estate › Connections**, test it, then **Discover** it. Supported sources: BigQuery, PostgreSQL
(12 and newer), Oracle (19c and newer) and SQL Server (2022; 2017 and 2019 untried). The agent image
carries their drivers. The statements that make a read-only login on each:
[`docs/connect-a-source.md`](docs/connect-a-source.md).

For a source on another network segment, register another agent in **Settings › Agents** (its
token is shown once) and run it there, pointed at this control plane:

```bash
docker run -d --restart unless-stopped \
  -e DATADEX_API_URL=http://<control-plane-host>:8080 \
  -e DATADEX_AGENT_TOKEN=<token from Settings › Agents> \
  ghcr.io/ontos-research/ontos/secure-agent:<version> python agent.py poll-runs
```

Claude Code, Codex and other MCP clients reach the same Door with an AI-client key of their own:
see [`docs/ai-access.md`](docs/ai-access.md).

## Behind a corporate proxy

The containers do not inherit the host's CA trust. They take `HTTP_PROXY`, `HTTPS_PROXY` and
`NO_PROXY` from `.env`, or from the shell that runs `install.sh`. A proxy exported in that shell
is passed into the containers too. Set these in `.env`:

```
HTTP_PROXY=http://proxy.corp.example:3128
HTTPS_PROXY=http://proxy.corp.example:3128
NO_PROXY=.corp.example,10.0.0.0/8         # extra internal domains or CIDRs
# Only if the proxy intercepts TLS: a host CA bundle that INCLUDES the proxy's root CA
ONTOS_CA_BUNDLE=/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem   # RHEL
```

There is no `.env` before the first run. Either copy `.env.example` to `.env` and add these lines
before you run `./install.sh` (it then fills in each secret and asks only for a missing license
key), or add them to `.env` after the first run and run `./install.sh --update`. Model calls go
through the proxy. Traffic between the stack's own services (PostgreSQL, the agent, the health
check) stays off it.

A proxy that wants a login answers `407 Proxy Authentication Required`. Put the login in the
proxy's address, and percent-encode every character in the user and password that is not a letter
or a digit (`%40` for `@`, `%24` for `$`, `%3A` for `:`). `install.sh` reads `.env` as shell,
where a bare `$` changes the password.

```
HTTPS_PROXY=http://<user>:<password>@proxy.corp.example:3128
HTTP_PROXY=http://<user>:<password>@proxy.corp.example:3128
```

If the container rejects the proxy's CA with `CERTIFICATE_VERIFY_FAILED: Missing Authority Key
Identifier` and the CA can't be corrected, `ONTOS_TLS_SKIP_VERIFY=1` in `.env` skips certificate
checks on model calls. Use it only because the proxy already ends the TLS.

The installer checks, from the agent's container, the model's host, and Google's sign-in and the
BigQuery API when the install names Google (a `google_service_account.json`, a Vertex project or
region in `.env`, or Claude on Vertex AI as the model). The agent checks a BigQuery connection's
hosts itself once the connection is assigned to it. To check its reach by hand:

```bash
docker compose exec secure-agent python3 agent.py egress-check --host bigquery.googleapis.com
```

## HTTPS

Put your certificate and its key next to `install.sh`, then run `./install.sh --update`:

```
tls/tls.crt   # PEM: the certificate, then its chain
tls/tls.key   # PEM: its private key
```

The installer then starts an HTTPS proxy on port 443 (`DATADEX_HTTPS_PORT`), makes plain HTTP on
port 8080 answer on this host only (it writes `DATADEX_BIND=127.0.0.1` to `.env`), and turns on
HSTS and the Secure cookie. Set `ONTOS_HTTPS_HOST` in `.env` to answer for one name only. Open
`https://<this-host>/operator`.

To end HTTPS at your own load balancer instead, point it at port 8080 and set `DATADEX_HSTS=1` and
`DATADEX_COOKIE_SECURE=1` in `.env`.

## Models inside your network

To keep every model call inside your network, list what Terazu may use in `.env`:

```
DATADEX_CUSTOM_LLM_URL=http://vllm.internal:8000/v1/chat/completions
DATADEX_MODEL_PROVIDERS=custom
DATADEX_MODEL_HOSTS=vllm.internal
```

Then choose **Your own endpoint (OpenAI-compatible)** in **Settings › Assistant** and name the
model your server runs. For Ollama, set `DATADEX_OLLAMA_URL` and allow `ollama` instead. A provider
or host outside these lists is refused before any connection opens, and each refusal is in the
audit trail. The assistant works with these models too: the control plane makes its calls, so the
address must be one the `control-plane` container reaches.

`DATADEX_LOCAL_MODEL_PROVIDERS` names the providers you vouch run inside your network: a model of
these may serve the Door's local model. No model reads a column classified Restricted or above,
local or not.

## Update

```bash
cd terazu
git pull                   # the current install.sh and compose files; your .env is untouched
```

Then set `ONTOS_VERSION` in `.env` to the new release (the same line in `.env.example` names it),
and run:

```bash
./install.sh --update      # pulls the new images, recreates the containers, keeps your data
```

`--update` asks nothing and reads only `.env`, never `.env.example`. It writes into `.env` only a
secret the install doesn't have yet, or the license key from `./license.key`. The control plane
brings its database up to date when it starts. It refuses to start if a required step fails, and
says which.

Update in the folder you installed from. In any other folder (a second clone, say) the installer stops
and says that Terazu is already installed on this machine: only the `.env` it was installed with opens
its database. Copy that `.env` into the new folder, with `tls/`, `siem/`, `google_service_account.json`,
`claude_code_oauth_token` and `docker-compose.override.yml` where you made any, then run
`./install.sh --update` there.

Updating to 0.3.3: nothing to set. Answers show while they are written, and a question you asked before is answered sooner. Update the
secure agent in the same step (`./install.sh --update` does): reading triggers, check rules and indexes needs it. Whoever uses the terminal runs `terazu update`.

Updating to 0.3.2: in the chat the answer comes first and the working is folded under it, with no Object or Link to approve on the way. The
terminal reaches your Terazu behind a company proxy by itself: whoever was told about `NO_PROXY` pastes the set-up lines from Settings again. Others run `terazu update`.

Updating to 0.3.1: the assistant now also runs in a terminal ([In a terminal](#in-a-terminal)). And the Objects page opens in seconds after a start or an update, also where Terazu knows thousands of procedures.
The first time after this update it still reads your code once more, and shows what it has meanwhile.

Updating to 0.3.0: the assistant can say why two numbers don't match, why a BigQuery or Informatica load failed and whether to run it again, and
what an Informatica mapping does. If you read Informatica Cloud, discover that connection again after the update.

Updating to 0.2.1 closes a protection gap: a value written inside imported code (a procedure, a view, a report) could reach
the AI model where the code used quotes in its own database's way. Rows of your tables were never part of it. Nothing else to
do, unless you read Informatica Cloud: then discover that connection again.

Updating to 0.2.0: the classic chat, pipelines, monitors and the app modes are gone, and what they stored stays in the
database. Discover each connection again to get the whole text of long views and procedures, which earlier versions cut.
Download the bridge again for each AI client (**Door › Agents and keys**), so the links it passes on open as they are. An
older bridge keeps working.

The Door's settings in `.env` (their names start with `DATADEX_DOOR_`) take effect from 0.1.78 on.
Before, nothing read them: check any you had put there.

An install made before 0.1.67 keeps its own `.env`. Where `ONTOS_ASSISTANT_WORKSPACE` is blank, the
assistant stays off after the update. To turn it on, set `ONTOS_ASSISTANT_WORKSPACE=default` in
`.env` (or the workspace's id, slug or name) and run `./install.sh --update` once. From then on,
saving a model in Settings › Assistant is enough. An install that already held a workspace gets
no trial: it keeps needing its key.

Coming from a version before 0.1.60: sign-in is now required. If nobody has an account yet, make
the first owner's account from the one-time link (the `setup-link` command above).

## Backup, restore and support

```bash
./install.sh --backup                     # one file in ./backups: the database dump and its manifest
./install.sh --restore backups/<file>.tar # checked before it replaces anything
./install.sh --rotate-key                 # a backup, then every stored secret sealed with a new key
./install.sh --support-bundle             # one file of counts, kinds and timings for support
./install.sh --logs [SERVICE]             # assistant, control-plane, secure-agent or postgres
```

A backup never holds `DATADEX_SECRETS_KEY`. A restore needs it, so keep it apart from the backups.
Never change that key in `.env` by hand: use `--rotate-key`.

The support bundle holds no value from your data, no SQL, no question or answer, no person, key
or token. Only with `--with-names` does it name connections, schemas, tables and hosts. It is
plain JSON: read it before you send it.

## Manage

The installer's last lines print the commands to manage the stack, with the compose files your
install uses. Use those. A plain `docker compose` reads only `docker-compose.yml` and does not know
the assistant's container. On a fresh install with no HTTPS, proxy CA or Google key file, they are:

```bash
./install.sh --status      # address, health, version, license, the assistant's model, then each container
./install.sh --status --full   # the same, with the compose tool's own table
./install.sh --logs control-plane    # the control plane's last lines (also: assistant, secure-agent, postgres)
./install.sh --stop        # stop (keeps data)
./install.sh --start       # start again; downloads nothing
./install.sh --update      # after setting a newer ONTOS_VERSION in .env, or after editing .env
```

To change a setting, edit `.env` and run `./install.sh --update`. Never delete `.env` to start
over: it holds the only key that reads the stored secrets.

### Removing Terazu and all its data

**This deletes every byte Terazu holds**: the database with your contract, notes, chats, accounts
and audit trail, and the stored connection secrets. It cannot be undone. Take a backup first
(`./install.sh --backup`) if anything in it may be needed again, and keep `.env` with it.

```bash
./install.sh --stop
docker compose -f docker-compose.yml -f docker-compose.assistant.yml down -v   # removes the data volumes too
```

That needs the folder and its `.env`. When they are gone and you want to start again from nothing,
this removes the same containers and volumes by name:

```bash
docker rm -f $(docker ps -aq --filter label=com.docker.compose.project=ontos)
docker volume rm ontos_pgdata ontos_seed
```

Then `./install.sh` installs afresh. It never starts over an existing `ontos_pgdata`: without the `.env`
that made it, nothing opens the data in it.

## License and support

The Terazu images are licensed software, not open source: see [LICENSE](LICENSE). They are free to
download and to try for 14 days; after the trial, a license key from Ontos Research is needed to
go on. For a license key, a renewal or support, contact Ontos Research: https://terazu.pages.dev/contact
