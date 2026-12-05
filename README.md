# Terazu

Terazu, by Ontos Research. Until 4 Dec 2026 the product was named Ontos. The name you read
changed. This repository, the images, the settings (`ONTOS_*`), file names and commands keep
`ontos`, so an existing install keeps working.

Terazu is for a company's data team. It helps the team write down what its data means, check a
number, and let AI agents work on the data while the values stay inside your network. It runs
on your own Linux host as two parts:

- the **control plane**: the API and the console, with its own PostgreSQL database;
- the **secure agent**: it connects out to your sources and runs every read there.

AI clients and the Terazu assistant reach your data only through **the Door**. The Door is closed
by default: a model gets table and column names, types and counts, and no values. A column
classified Restricted or above is read by no model. Every call is on the Door's Trail.

## Read more

- [`docs/what-is-terazu.md`](docs/what-is-terazu.md): the product in one page
- [`docs/using-terazu.md`](docs/using-terazu.md): what to do first, step by step
- [`docs/capabilities.md`](docs/capabilities.md): what is in the console
- [`docs/ai-access.md`](docs/ai-access.md): connect Claude Code, Codex or another MCP client

Looking at this repository with an AI assistant? Point it at [`AGENTS.md`](AGENTS.md).

## Before you install

- **A Linux host** with Docker and its compose plugin, or Podman. RHEL on x86_64 is the target.
  A starting size, not yet measured on a client: 4 vCPU, 8 GB of memory, 50 GB of disk.
- **On the host:** `git`, `curl` and `python3`. `install.sh` uses them.
- **Network:** the host must reach your data sources (the agent connects out to them), the image
  registry `ghcr.io`, Docker Hub (for `pgvector/pgvector:pg16`), and your model's endpoint.
- **A license key** from Ontos Research. The images are free to download; the control plane will
  not start without a valid license.
- **A model**, if you want the Terazu assistant: Claude on Google Cloud Vertex AI (see
  [The Terazu assistant](#the-terazu-assistant)).
- **A read-only login** for each source you will connect.

## Install

**1. Check that the images come from Ontos Research (optional).** They are public and signed with
[cosign](https://docs.sigstore.dev/). `cosign.pub` is in this repository; no registry login is
needed:

```bash
cosign verify --key cosign.pub ghcr.io/ontos-research/ontos/control-plane:0.1.66
cosign verify --key cosign.pub ghcr.io/ontos-research/ontos/secure-agent:0.1.66
```

**2. Get the kit and make your `.env`:**

```bash
git clone https://github.com/ontos-research/ontos.git
cd ontos
cp .env.example .env
```

`.env` must exist before the first run: its `ONTOS_REGISTRY` line tells `install.sh` to pull the
images from `ghcr.io/ontos-research/`.

**3. Give it the license.** Either save the file Ontos Research sent you as `license.key` next to
`install.sh`, or paste the key into `.env` as `ONTOS_LICENSE=<key>`.

**4. Run the installer:**

```bash
./install.sh
```

Because `.env` exists, the installer asks no questions. It:

1. finds Docker or Podman;
2. generates the database password, the secrets key and the gateway token, and writes them into
   `.env`;
3. reads the license (from `.env`, or from `./license.key` into `.env`), and stops before
   starting anything if there is none;
4. checks the model endpoint, if `.env` holds a model key;
5. pulls the images, starts PostgreSQL, the control plane and one secure agent, and waits for the
   control plane to be healthy;
6. prints a one-time link to make the first owner's account;
7. checks that the agent can reach Google's sign-in, the BigQuery API and the model's host, and
   prints the `.env` lines that fix a failure. This check never stops the install.

Then open `http://<this-host>:8080/operator`.

### The first owner's account

Sign-in is on from the first start. The installer prints a one-time **setup link**, valid for 24
hours. The account made with it owns every workspace on this install. Until it is used, nobody
else can make an account. To make a new link (the last one stops working):

```bash
docker compose exec control-plane python3 apps/api/main.py setup-link
```

The link uses this host's name. If people reach the host by another address, set
`DATADEX_PUBLIC_URL` in `.env` (for example `https://terazu.company.com`) and run
`./install.sh --update`.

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

## The Terazu assistant

The Terazu assistant is the console's Chat working as an agent. It reaches your data only through
the Door, with a key of its own. It shows a result's rows to you alone, and can place their values
in its answer without seeing them. When it needs to see columns the Door withholds, it asks you on
a card: this result once, for this chat, or, for a workspace owner, for good after a second step.
It never reads a classified column. It records what it learns as notes, which a person confirms.

It is off until you turn it on. It serves one workspace per install, for its editors, admins and
owners. Viewers, and every other workspace, keep the classic chat.

To turn it on:

1. **Set up the model in Google Cloud.** Enable the Claude model in **Vertex AI › Model Garden**
   for your project, and give a service account the **Vertex AI User** role
   (`roles/aiplatform.user`).
2. **Give Terazu the service account's key.** Either save the JSON key as
   `google_service_account.json` next to `install.sh`, or paste it in **Settings › Assistant**.
   On Google Cloud itself (a VM with a service account, or GKE with Workload Identity) no key is
   needed. In `.env`, `ANTHROPIC_VERTEX_PROJECT_ID` names the project (blank: the key's own) and
   `CLOUD_ML_REGION` the region (blank: `global`).
3. **In that workspace, choose Claude on Vertex AI (Google Cloud)** and the model in
   **Settings › Assistant**.
4. **Name the workspace in `.env`**, by its id, slug or name. The workspace the install made is
   `default`:

   ```
   ONTOS_ASSISTANT_WORKSPACE=default
   ```

   `ONTOS_ASSISTANT_MODELS` is optional: the Claude models the chat offers, the first the default
   (for example `claude-sonnet-5-5,claude-haiku-5-5`). Blank offers the model the workspace chose.
5. **Run `./install.sh --update`.**

That starts one more container, `assistant`, from the control plane's image. It holds none of the
control plane's secrets, publishes no port, and calls the model the workspace chose. The install
makes its AI-client key (the account `ontos-assistant` under **Door › Agents and keys**). The host
needs HTTPS egress to `aiplatform.googleapis.com` (or your region's) and `oauth2.googleapis.com`;
the proxy settings in `.env` apply to it.

If it is off, the Chat says why in a line above the earlier chat, and its log says the same:

```bash
./install.sh --logs assistant
```

After you change the workspace's model in Settings › Assistant, run `./install.sh --update` again.
To turn the assistant off, blank `ONTOS_ASSISTANT_WORKSPACE` and update.

The assistant follows the install's model routing. With `DATADEX_LLM_PROVIDER` set in `.env`, it
uses that provider, or stays off and says so when that provider is not Claude on Vertex AI or
Claude with an Anthropic API key.

Before it can read your data, a person connects a source and allows AI client SQL on it (see
[`docs/using-terazu.md`](docs/using-terazu.md)).

## Connecting your data

The bundled agent reaches sources on the same network as this host. Add a connection in
**Estate › Connections**, test it, then **Discover** it. The agent image carries the drivers for
Oracle (with Oracle Instant Client, for older password verifiers), SQL Server (ODBC Driver 18),
PostgreSQL and BigQuery.

For a source on another network segment, register another agent in **Settings › Agents** (its
token is shown once) and run it there, pointed at this control plane:

```bash
docker run -d --restart unless-stopped \
  -e DATADEX_API_URL=http://<control-plane-host>:8080 \
  -e DATADEX_AGENT_TOKEN=<token from Settings › Agents> \
  ghcr.io/ontos-research/ontos/secure-agent:<version> python agent.py poll-runs
```

## Behind a corporate proxy

The containers do not inherit the host's CA trust. They take `HTTP_PROXY`, `HTTPS_PROXY` and
`NO_PROXY` from `.env`, or from the shell that runs `install.sh`. A proxy exported in that shell
is passed into the containers too. Set these in `.env` before installing:

```
HTTP_PROXY=http://proxy.corp.example:3128
HTTPS_PROXY=http://proxy.corp.example:3128
NO_PROXY=.corp.example,10.0.0.0/8         # extra internal domains or CIDRs
# Only if the proxy intercepts TLS: a host CA bundle that INCLUDES the proxy's root CA
ONTOS_CA_BUNDLE=/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem   # RHEL
```

Then run `./install.sh` (or `--update`). Model calls go through the proxy. Traffic between the
stack's own services (PostgreSQL, the agent, the health check) stays off it.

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

To check the agent's reach by hand:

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

Then choose **Your own endpoint (OpenAI-compatible)** in **Settings › Assistant**. A provider or
host outside these lists is refused before any connection opens, and each refusal is in the audit
trail. `DATADEX_LOCAL_MODEL_PROVIDERS` names the providers you vouch run inside your network: a
model of these may serve the Door's local model. No model reads a column classified Restricted or
above, local or not.

The Terazu assistant needs Claude on Vertex AI or Claude with an Anthropic API key. When the lists
leave both out, it stays off and the Chat is the classic chat.

## License states

The license is checked offline, at start and while running:

| State | What happens |
|---|---|
| valid | full operation |
| expired 14 days or less | runs, and warns you to renew |
| expired more than 14 days | runs read-only: existing data reads, new runs are blocked |
| missing or invalid | the control plane will not start |

Check it at any time: `curl http://<host>:8080/api/v1/license`.

## Update

```bash
git pull                   # the current install.sh and compose files; your .env is untouched
# set ONTOS_VERSION in .env to the new release, then:
./install.sh --update      # pulls the new images, recreates the containers, keeps your data
```

The control plane brings its database up to date when it starts. It refuses to start if a
required step fails, and says which. `install.sh --update` also generates any key `.env` lacks
(the database password, the secrets key, the gateway token) and keeps everything else.

From 0.1.65 the assistant's chats are kept across updates. Coming from a version before 0.1.60:
sign-in is now required, and if nobody has an account yet, the first owner's account is made from
the one-time link above.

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

The support bundle holds no value from your data, no SQL, no question or answer, no person, host
name, key or token. It is plain JSON: read it before you send it.

## Manage

```bash
docker compose ps
docker compose logs -f control-plane
docker compose logs -f secure-agent
docker compose down          # stop (keeps data)
docker compose down -v       # stop and wipe all data
```

## License and support

The Terazu images are licensed software, not open source: see [LICENSE](LICENSE). They are free to
download; a valid license key is needed to run them. For a license key, a new version or support,
contact Ontos Research.
