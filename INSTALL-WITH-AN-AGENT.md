# Install Terazu with a coding agent

You are an AI coding agent (Claude Code, Codex or a similar tool). A person has asked you to install
Terazu, by Ontos Research, on the machine you are working on. Follow this file from top to bottom.
It is written so that you need nothing else: no web search, no other page, no guessing.

Terazu is self-hosted software for a company's data team. It runs as a few containers and serves a
console in the browser. Some file names and settings keep its earlier name, `ontos`; that is correct.

## Rules for every step

1. **No key ever passes through this chat.** Never ask the person to paste a license key, an API key
   or a password to you, and never print one. Keys go into files the person writes themselves.
2. **Never read `.env`, `license.key` or `model.key`.** You may check that a file exists and is not
   empty. Do not open, print, search or summarise them. One command in this file touches `.env`: in
   "Updating an install" it changes the version line and shows nothing of the file.
3. **Run only the commands in this file.** No `sudo`. No edits to `install.sh` or the compose files.
   Nothing that removes data: no `docker compose down -v`, no `docker volume rm`, no `prune`.
4. **Keep it on this machine.** No tunnels, port forwards or firewall changes. Do not make the
   console reachable from the internet.
5. **When a step fails**, use "When something fails" below once. If it fails again, stop. Tell the
   person the command, the last 20 lines it printed, and what you tried. Do not improvise a fix.
6. **Ask the person only where a step says Ask.**

## Step 1. Check the machine

```sh
uname -s; uname -m
docker version --format '{{.Server.Version}}'
docker compose version
git --version
curl --version | head -1
df -h . | tail -1
```

- `uname -s` prints `Linux` and `uname -m` prints `x86_64` (an Intel or AMD machine; Linux inside Windows, WSL2,
  counts), with Docker Engine and the compose plugin: go on.
- `uname -m` prints `aarch64` or `arm64`, or `uname -s` prints `Darwin`: stop. This version's images are built for
  Linux on Intel and AMD processors (x86-64) only. An ARM Linux machine and a Mac with Apple Silicon can't run them:
  the installer stops on both before it downloads anything. A Mac with an Intel processor isn't supported either. Tell
  the person Terazu needs a Linux machine with an Intel or AMD processor.
- Anything else: stop, and tell the person the same.
- `docker version` fails: Docker is not installed or not running. Say so and stop. Install Docker
  only if the person asks you to.
- Less than 2 GB free on this disk: say so and stop.

Then see whether port 8080 is already taken:

```sh
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/health
```

- `000`: the port is free. Go on.
- `200`: Terazu already runs here. **Ask** whether to update it; if yes, use "Updating an install".
- Anything else: another program has the port. **Ask** for a free port number, then run
  `export DATADEX_PORT=<that number>` before Step 4 and use that number wherever this file says 8080.

## Step 2. Get the kit

```sh
git clone https://github.com/ontos-research/ontos.git terazu
cd terazu
```

If a folder `terazu` with a file `.env` in it already exists, this machine has an install. Do not
delete or overwrite it. Use "Updating an install". An install may also be in a folder of another name:
the installer finds its data and stops before it changes anything (see "When something fails").

## Step 3. The two keys (Ask)

Tell the person this, in your own words, and wait until they say it is done:

- **The license key, optional.** "If you have a Terazu license key, save it as a single line in the
  file `terazu/license.key`, using your own editor or terminal. Do not paste it here." Without one,
  Terazu runs a 14-day trial; a key added later goes in that file, then `./install.sh --update`.
- **A model key, optional.** "If you want the assistant working from the first minute, save the API
  key of your model provider (OpenAI, Anthropic, Google Gemini, Groq or DeepSeek) as a single line
  in `terazu/model.key`. You can skip this and choose a model later in the console, under
  Settings › Assistant."

Then check, without opening the files:

```sh
test -s license.key && echo "license.key is there" || echo "no license.key: the 14-day trial"
test -s model.key && echo "model.key is there" || echo "no model.key: the model is chosen later"
chmod 600 license.key model.key 2>/dev/null
```

One case needs a question. If the person says their model key starts with `sk-` and is from OpenAI
or DeepSeek (an older OpenAI key looks like that), **Ask** which of the two it is. They tell you
the provider's name, never the key. Then run this before Step 4:

```sh
export DATADEX_SEED_LLM_PROVIDER=openai    # or: deepseek
```

## Step 4. Install

```sh
./install.sh < /dev/null
```

Run it exactly like this: with no terminal attached it asks nothing and reads the two key files.
The first run downloads the images and takes several minutes. Do not interrupt it. If your tool
limits how long a command may run, start it in the background, send its output to a file, and wait
for Step 5 to pass (allow 15 minutes).

It worked when the output has the line `Control plane healthy.` and a block that starts
`✅ Terazu is`.

## Step 5. Check

```sh
curl -fsS http://127.0.0.1:8080/health
./install.sh --status
```

The first command must print a line of JSON that contains `"build"`. If `DATADEX_BIND` in `.env` names one address of
this machine, Terazu answers only there: use it in place of `127.0.0.1`. The second must print the
line `Health    : healthy`, then the containers running.

## Step 6. Hand over (the person does this)

From the installer's output, give the person these, once:

1. **The setup link**, the line under "First owner: open this link". It makes the first account,
   works once and expires after 24 hours. Do not open it yourself.
2. If the output has a line that starts `On this machine:`, that is the same link for a browser on
   this same machine. If their browser is on another machine and cannot open the link: keep
   everything from `/?setup=` to the end and put this machine's own address in front of it.
3. If the output has this line, point 4 below is theirs to do; tell them so:
   `No model yet: after signing in, choose one in Settings › Assistant (the chat waits until you do).`

Then tell them what to do in the console, in this order:

1. Open the setup link and create the account.
2. Connect a database: Estate › Connections › New connection, then Test (in the row's menu), then Discover.
3. In that connection's row menu, choose **Turn AI client SQL on**. Until then every question is refused.
4. If they saved no `model.key`: choose a model in Settings › Assistant.
5. Open Chat and ask a question.

One optional question. **Ask** whether to load the made-up sample company, Meridian Retail, so they
can try the assistant before they connect a database of their own. Every name and figure in it is
invented. Only if they say yes, run:

```sh
./install.sh --sample < /dev/null
```

It asks nothing and prints what it made. With it loaded, points 2 and 3 above are done for the
sample. Taking it away later is the person's decision: `./install.sh --sample-remove`.

## When something fails

| What you see | What it means | What to do |
|---|---|---|
| `No container engine found` | Docker is missing or not running | Say so and stop |
| `The Terazu trial ended` | The install ran 14 days without a license key | It still starts and people can sign in and read. Tell the person a license key from Ontos Research is needed and that they ask for one at https://terazu.pages.dev/contact: they save it as `terazu/license.key`, then you run "Updating an install" |
| `is built for Linux on an Intel or AMD processor` | This machine has an ARM processor, and this version has no build for it | Nothing was downloaded or changed. Tell the person and stop |
| `Terazu is already installed on this machine` | Its database is here, and this folder has no `.env` that opens it | Nothing was changed. The message names the folder it was installed from when it can: go to that folder and use "Updating an install". If the folder or its `.env` is gone, tell the person what the message says and stop. Never remove the data |
| `Pull failed` | The image download did not go through, after the installer's own three tries | Run Step 4 once more. If it fails again, the machine may sit behind a proxy: tell the person, and stop |
| `Control plane not healthy yet` | It is still starting | Wait two minutes and run Step 5. If it still fails, show the person the last lines of `./install.sh --logs control-plane` |
| `Terazu isn't running here`, or `Health    : not answering` | It was stopped, or the machine restarted | `./install.sh --start < /dev/null` (it downloads nothing), then Step 5 |
| Step 5 answers on another port only | `DATADEX_PORT` was set | Use that port |
| An AI client on this machine (Claude Code, Codex) says `HTTP 407` or `Proxy Authorization Required` when it connects to Terazu | The machine sends web traffic through a company proxy, and the client's call to Terazu went out through it | Terazu is on this machine, so the call must not use the proxy. Give the client the address `http://127.0.0.1:<port>/api/v1/mcp`; for any other address add the host to `NO_PROXY` and `no_proxy` for that client. `env \| grep -i _proxy` shows whether a proxy is set (never show its password to the person or in this chat) |
| The setup link does not open | The link uses this machine's own host name | See Step 6, point 2 |
| The setup link was lost or has expired | It works once, for 24 hours | `./install.sh --setup-link < /dev/null` prints a new one (the last one stops working); give it to the person as in Step 6. If it says Terazu already has an account, the first owner exists: tell the person to sign in |
| The Chat says the assistant has not started | No model is chosen yet, or its key was not accepted | `./install.sh --status` says `Assistant : no model yet` until one is chosen; `./install.sh --logs assistant` prints the reason in one line |
| `That is a Claude sign-in token` | `model.key` holds a sign-in token, not an API key | Tell the person Terazu needs an API key, or none for now |

## Updating an install

```sh
cd terazu
git pull
v=$(sed -n 's/^ONTOS_VERSION=//p' .env.example | head -n 1)
sed "s/^ONTOS_VERSION=.*/ONTOS_VERSION=$v/" .env > .env.next && chmod 600 .env.next && mv .env.next .env
./install.sh --update < /dev/null
```

The two middle lines move the install to the version the kit now names; without them the update keeps
the old version. Everything else in `.env` and every byte of data is kept. It ends `✅ Terazu is updated.`
when the version changed, and `✅ Terazu is started. It was already up to date.` when it did not. Then
run Step 5.

## Stopping it (only when the person asks)

```sh
cd terazu
./install.sh --stop
```

This stops Terazu and keeps all its data. To start it again (downloading nothing):

```sh
cd terazu
./install.sh --start < /dev/null
```

It ends `✅ Terazu is started.` Removing the data is not part of this file: if the person asks for it,
tell them it is in the kit's `README.md` and let them run it themselves.

## Your last message to the person

Five short lines: whether Terazu is installed; the console's address
(`http://localhost:8080/operator` on this machine); the setup link, once; what they do next (the
five points of Step 6); anything that did not work, with the command and what it printed.
