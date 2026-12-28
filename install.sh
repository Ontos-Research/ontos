#!/usr/bin/env bash
# Terazu self-hosted installer — one command to a running control plane + agent.
#
# Three ways to run:
#   * From the repo (online): builds the images from source.
#   * From an offline bundle (air-gapped): loads pre-built images (see build-bundle.sh).
#   * From a registry (GHCR): pulls prebuilt images (ONTOS_REGISTRY in .env, or in .env.example on a first run).
# The mode is auto-detected; override with --offline / --build / --registry.
#
# Usage:  ./install.sh [--update|--start] [--offline|--build|--registry] [--skip-preflight] [--no-build]
#   --update          reuse existing .env + data, refresh images, recreate containers
#   --offline         force offline mode (load images.tar.gz, no build)
#   --build           force build mode (compile images from the repo)
#   --registry        force registry mode (docker compose pull from ONTOS_REGISTRY)
#   --skip-preflight  don't probe the LLM endpoint
#   --no-build        (build mode) start without rebuilding images
# On an installed Terazu (README "Backup, restore and a new secrets key"):
#   --backup [--to DIR]        one file: the database's pg_dump and its manifest (never the key)
#   --restore FILE [--yes]     that backup back, checked before it replaces anything
#   --rotate-key [--yes]       a backup, then every stored secret sealed with a new key
#   --support-bundle [--with-names] [--to DIR]
#                              one file to email Terazu's support: counts, kinds and timings, never a
#                              value, SQL, question or answer (README "The support bundle")
#   --logs [SERVICE]           the last lines a service logged (assistant, control-plane, secure-agent, postgres)
#   --sample                   load Meridian Retail, a made-up sample company, to try the assistant on (asks nothing)
#   --sample-remove            take the sample company away again (its guide: the-sample-company.md)
#   --status [--full]          the console's address, health, version, license, the assistant's model, then each container
#                              (--full: the compose tool's own table of them)
#   --stop                     stop the install and keep every byte of its data (start again: ./install.sh --start)
#   --start                    start what is installed again, downloading nothing (after --stop or a restart)
#   --setup-link               a new one-time setup link for the first owner (the last one stops working)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

log()  { printf '\033[1;36m[ontos]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[ontos]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ontos]\033[0m %s\n' "$*" >&2; exit 1; }

MODE=""; UPDATE=0; START=0; SKIP_PREFLIGHT=0; BUILD_FLAG="--build"; FORCE_RECREATE=""
TASK=""; RESTORE_FILE=""; BACKUP_DIR=""; ASSUME_YES=0; SUPPORT_NAMES=""; LOG_SERVICE=""; STATUS_FULL=0
while [ $# -gt 0 ]; do
  case "$1" in
    --offline)  MODE=offline ;;
    --build)    MODE=build ;;
    --registry) MODE=registry ;;
    --update)  UPDATE=1; FORCE_RECREATE="--force-recreate" ;;
    --start)   START=1 ;;
    --skip-preflight) SKIP_PREFLIGHT=1 ;;
    --no-build) BUILD_FLAG="" ;;
    --backup)     TASK=backup ;;
    --restore)    TASK=restore; RESTORE_FILE="${2:-}"; [ -n "$RESTORE_FILE" ] || die "--restore needs the backup file: ./install.sh --restore backups/ontos-backup-<time>.tar"; shift ;;
    --rotate-key) TASK=rotate-key ;;
    --support-bundle) TASK=support-bundle ;;
    --logs)       TASK=logs; case "${2:-}" in ""|--*) ;; *) LOG_SERVICE="$2"; shift ;; esac ;;
    --with-names) SUPPORT_NAMES="--with-names" ;;
    --to)         BACKUP_DIR="${2:-}"; [ -n "$BACKUP_DIR" ] || die "--to needs a folder for the file it writes."; shift ;;
    --yes)        ASSUME_YES=1 ;;
    --sample)        TASK=sample ;;
    --sample-remove) TASK=sample-remove ;;
    --status)        TASK=status ;;
    --stop)          TASK=stop ;;
    --full)          STATUS_FULL=1 ;;
    --setup-link)    TASK=setup-link ;;
    -h|--help) sed -n '2,31p' "$SCRIPT_DIR/$(basename "$0")" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
  shift
done
if [ -n "$TASK" ] && [ ! -f "$SCRIPT_DIR/.env" ]; then
  die "--$TASK works on an installed Terazu, and there is no .env here: run ./install.sh first."
fi
# --start: what is installed, started again with its own .env and images: nothing downloaded, loaded or built, no
# container recreated. It goes the update's way through .env (asks nothing), and stops short of the update's downloads.
if [ "$START" -eq 1 ]; then
  [ "$UPDATE" -eq 0 ] || die "--start and --update are two ways to start: --update downloads the images again first, --start doesn't. Choose one."
  UPDATE=1; FORCE_RECREATE=""
fi

# --- 1. Detect container engine + compose ----------------------------------
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  ENGINE=docker; COMPOSE="docker compose"
elif command -v docker-compose >/dev/null 2>&1; then
  ENGINE=docker; COMPOSE="docker-compose"
elif command -v podman >/dev/null 2>&1 && podman compose version >/dev/null 2>&1; then
  ENGINE=podman; COMPOSE="podman compose"
elif command -v podman-compose >/dev/null 2>&1; then
  ENGINE=podman; COMPOSE="podman-compose"
else
  die "No container engine found. Install Docker (with the compose plugin) or Podman."
fi
# On a Mac, Docker Desktop's command answers while the app itself is stopped, and every later step would stop on the
# engine's own words ("Cannot connect to the Docker daemon"; the download's three tries blamed the network). Asked once
# here, on a Mac only: whether the engine answers.
if [ "$ENGINE" = docker ] && [ "$(uname -s)" = Darwin ] && ! docker info >/dev/null 2>&1; then
  die "Docker isn't running on this Mac: start Docker Desktop, wait until it says it is running, then run this again."
fi
# The compose tool's own progress lines (Pulling, Creating, Stopping, Removing: one line each, 30 and more) say nothing a
# person needs when no terminal shows them redrawn in place: then they are left out with the tool's own quiet mode, where
# it has one (Docker Compose v2's --progress quiet; asked of the tool, never guessed from its version). Its errors are
# still printed in full. At a terminal, and with a tool that has no quiet mode, its output is as it always was.
COMPOSE_QUIET=""
if [ ! -t 1 ] && $COMPOSE --progress quiet version >/dev/null 2>&1; then COMPOSE_QUIET="--progress quiet"; fi

# --- 2. Resolve mode (offline vs build) ------------------------------------
# The public kit names its registry and image version in .env.example. On a first run (no .env yet) they are
# read from there, so the kit installs without a hand-made .env. Once .env exists, only .env counts.
SAMPLE_REGISTRY=""; SAMPLE_VERSION=""
if [ ! -f .env ] && [ -f .env.example ]; then
  SAMPLE_REGISTRY="$(sed -n 's/^ONTOS_REGISTRY=//p' .env.example | tail -n 1 | tr -d ' \r')"
  SAMPLE_VERSION="$(sed -n 's/^ONTOS_VERSION=//p' .env.example | tail -n 1 | tr -d ' \r')"
fi
if [ -z "$MODE" ]; then
  if [ -f .env ] && grep -q '^ONTOS_REGISTRY=.' .env; then MODE=registry
  elif [ -f images.tar.gz ]; then MODE=offline
  elif [ -f docker-compose.build.yml ]; then MODE=build
  elif [ ! -f .env ] && [ -n "${ONTOS_REGISTRY:-$SAMPLE_REGISTRY}" ]; then MODE=registry
  else die "Cannot determine mode: set ONTOS_REGISTRY in .env (registry), or provide images.tar.gz (offline) / docker-compose.build.yml (build)."
  fi
fi
case "$MODE" in
  offline|registry) FILES="-f docker-compose.yml"; BUILD_FLAG="" ;;
  build) FILES="-f docker-compose.yml -f docker-compose.build.yml" ;;
esac
# >>> image-processors (scripts/install_one_command_smoke_test.py runs this block)
# THE ONE PLACE that says which processors this kit's version is built for: "amd64", or "amd64 arm64" once a release
# pushes both. The README, INSTALL-WITH-AN-AGENT.md and the kit's README say the same (the smoke compares them with this
# line). On a machine it has no build for, a download would fail three times and blame the network, so it is said here,
# before anything is downloaded, asked or written. An install that pins another version than the kit's goes on: that
# version may have a build, and the download's own check (5b) reads the registry's list.
IMAGE_PROCESSORS="amd64"
engine_processor() { # the processor the engine's images run on: amd64, arm64, or what the machine calls it
  local arch
  # An ARM machine told to run the Intel images on purpose (Docker's emulation).
  case "${DOCKER_DEFAULT_PLATFORM:-}" in linux/amd64*) echo amd64; return ;; esac
  arch="$(${ENGINE:-docker} version --format '{{.Server.Arch}}' 2>/dev/null || true)"
  [ -n "$arch" ] || arch="$(uname -m)"
  case "$arch" in x86_64) echo amd64 ;; aarch64) echo arm64 ;; *) echo "$arch" ;; esac
}
arm_machine() { # how a person knows this machine
  if [ "$(uname -s)" = Darwin ]; then echo "a Mac with Apple Silicon"; else echo "an ARM machine (arm64)"; fi
}
version_line() { sed -n 's/^ONTOS_VERSION=//p' "$1" 2>/dev/null | tail -n 1 | tr -d ' \r'; }
if [ "$MODE" = registry ] && [ "$START" -eq 0 ] && [ -z "$TASK" ]; then
  _wanted="${ONTOS_VERSION:-}"; _kit=""
  if [ -f .env ]; then _wanted="$(version_line .env)"; fi
  if [ -f .env.example ]; then _kit="$(version_line .env.example)"; fi
  if [ -z "$_kit" ] || [ -z "$_wanted" ] || [ "$_kit" = "$_wanted" ]; then
    case " $IMAGE_PROCESSORS " in
      *" $(engine_processor) "*) ;;
      *" arm64 "*) ;;  # built for both, so an unknown name is left to the download
      *) if [ "$(engine_processor)" = arm64 ]; then
           if [ -f .env ]; then warn "To keep the version this install runs now, set ONTOS_VERSION in .env back to it."; fi
           die "Terazu${_kit:+ $_kit} is built for Linux on an Intel or AMD processor (x86-64) only, and this is $(arm_machine). Install it on a Linux machine with an Intel or AMD processor. Nothing was downloaded or changed."
         fi ;;
    esac
  fi
fi
# <<< image-processors
log "Engine: ${COMPOSE} · mode: ${MODE}$([ "${START:-0}" -eq 1 ] && echo ' · start' || { [ "$UPDATE" -eq 1 ] && echo ' · update'; })"

rand() { openssl rand -hex "${1:-16}" 2>/dev/null || od -An -tx1 -N"${1:-16}" /dev/urandom | tr -d ' \n'; }
# A question is asked only at a terminal, and never for a value the environment already gives.
ask() { # ask <var> <prompt> <default>
  local __var=$1 __prompt=$2 __default=${3:-} __reply=""
  [ -z "${!__var:-}" ] || return 0
  if [ -t 0 ]; then
    read -r -p "$(printf '\033[1;36m? \033[0m%s%s: ' "$__prompt" "${__default:+ [$__default]}")" __reply || true
  fi
  printf -v "$__var" '%s' "${__reply:-$__default}"
}
ask_secret() { # ask_secret <var> <prompt>: as ask, with the typing hidden and never shown back
  local __var=$1 __prompt=$2 __reply=""
  [ -z "${!__var:-}" ] || return 0
  if [ -t 0 ]; then
    read -r -s -p "$(printf '\033[1;36m? \033[0m%s: ' "$__prompt")" __reply || true
    printf '\n' >&2
  fi
  printf -v "$__var" '%s' "$__reply"
}
# The provider a model API key is for, told from the shape each provider documents for its keys, only where that shape
# is certain: Anthropic's API keys begin sk-ant- (sk-ant-api, sk-ant-usr, sk-ant-svc), OpenAI's project and service-account keys sk-proj- and sk-svcacct-,
# Groq's gsk_, Google's (Gemini) AIza. A plain sk- key is OpenAI's older shape and DeepSeek's too: "" (asked). Any other
# sk-ant- that is a Claude sign-in token (sk-ant-oat, sk-ant-ort, sk-ant-sid) is never used by Terazu.
key_provider() {
  case "$1" in
    sk-ant-oat*|sk-ant-ort*|sk-ant-sid*) echo subscription ;;
    sk-ant-*)               echo claude_code ;;
    sk-proj-*|sk-svcacct-*) echo openai ;;
    gsk_*)                  echo groq ;;
    AIza*)                  echo gemini ;;
    *)                      echo "" ;;
  esac
}
# A license as the control plane reads it: ONTOS-, then two base64url parts joined by a dot (licensing.py).
license_shaped() { printf '%s' "$1" | grep -Eq '^(ONTOS-)?[A-Za-z0-9_-]+=*\.[A-Za-z0-9_-]+=*$'; }
env_set() { # env_set NAME VALUE: each NAME= line in .env takes VALUE, or the line is added; .env is mode 600 after
  # The value reaches awk through its environment, never an argument another user's ps could show.
  if grep -q "^$1=" .env 2>/dev/null; then
    ( umask 077; ONTOS_ENV_NAME="$1" ONTOS_ENV_VALUE="$2" awk \
        'BEGIN { n = ENVIRON["ONTOS_ENV_NAME"] "="; v = ENVIRON["ONTOS_ENV_VALUE"] } index($0, n) == 1 { print n v; next } { print }' \
        .env > .env.writing ) || { rm -f .env.writing; die "Couldn't write $1 into .env."; }
    cat .env.writing > .env
    rm -f .env.writing
  else
    printf '%s=%s\n' "$1" "$2" >> .env
  fi
  chmod 600 .env
}

# >>> data-volume (scripts/install_one_command_smoke_test.py runs this block)
# The database lives in the volume <project>_pgdata, whichever folder Terazu is run from, and only the .env it was made
# with opens it: PostgreSQL keeps the password it began with, and the secrets key reads every stored secret. So a folder
# with no such .env (an unpacked new bundle, a second clone, a lost .env) never installs over it.
DATA_PROJECT="${COMPOSE_PROJECT_NAME:-ontos}"
data_volume_here() { ${ENGINE:-docker} volume inspect "${DATA_PROJECT}_pgdata" >/dev/null 2>&1; }
installed_from() { # the folder the installed containers were started from, while there are any; else nothing
  ${ENGINE:-docker} ps -a --filter "label=com.docker.compose.project=${DATA_PROJECT}" \
    --format '{{.Label "com.docker.compose.project.working_dir"}}' 2>/dev/null | head -n 1 || true
}
stop_over_data() {
  local from
  from="$(installed_from)"
  warn "Terazu is already installed on this machine: its data is in the volume ${DATA_PROJECT}_pgdata, and this folder has no .env that opens it. Nothing was changed."
  if [ -n "$from" ] && [ "$from" = "$SCRIPT_DIR" ]; then
    warn "It was installed from this folder, and its .env is gone. Put that .env back from your copy of it, then run ./install.sh --update."
  else
    warn "To go on with that install, copy .env from ${from:-the folder it was installed from} into this folder, with any of these you made there: tls/, siem/, google_service_account.json, claude_code_oauth_token, docker-compose.override.yml. Then run ./install.sh --update."
  fi
  die "To start again from nothing instead, remove the old data first: README.md, \"Removing Terazu and all its data\"."
}
# <<< data-volume

# --- 3. Configure .env -----------------------------------------------------
DATADEX_PORT="${DATADEX_PORT:-8080}"
if [ "$UPDATE" -eq 1 ]; then
  if [ ! -f .env ]; then
    if data_volume_here; then stop_over_data; fi
    die "--$([ "${START:-0}" -eq 1 ] && echo start || echo update) needs an existing .env, and nothing is installed here yet: run ./install.sh first."
  fi
  set -a; . ./.env; set +a
  log "Reusing existing .env (data volume preserved)."
  # --update keeps the version .env names. A kit pulled since may name a newer one: said, with the one line to change,
  # never changed here (an install moves to another version only when its operator says so). --start downloads nothing.
  _kit_version=""
  [ -f .env.example ] && [ "${START:-0}" -eq 0 ] && _kit_version="$(sed -n 's/^ONTOS_VERSION=//p' .env.example 2>/dev/null | head -n 1 || true)"
  if [ "${ONTOS_VERSION:-}" = latest ]; then  # no pin: each update takes the newest release
    log "Your .env follows the newest release (ONTOS_VERSION=latest)."
  elif [ -n "$_kit_version" ] && [ -n "${ONTOS_VERSION:-}" ] && [ "$_kit_version" != "$ONTOS_VERSION" ]; then
    warn "This kit names version $_kit_version and this install's .env pins $ONTOS_VERSION: the update keeps $ONTOS_VERSION. To move to $_kit_version, set ONTOS_VERSION=$_kit_version in .env and run ./install.sh --update again."
  fi
elif [ -f .env ]; then
  # Never "delete it": .env holds DATADEX_SECRETS_KEY, the one key that reads every stored secret.
  [ -n "$TASK" ] || log ".env is kept as it is. To change a setting, edit .env and run ./install.sh --update."
  set -a; . ./.env; set +a
else
  if data_volume_here; then stop_over_data; fi
  log "First run — configuring .env"
  POSTGRES_PASSWORD="$(rand 16)"
  DATADEX_SECRETS_KEY="$(rand 32)"
  DATADEX_GATEWAY_TOKEN="$(rand 32)"
  # Asked only what can't be made up here: the model's API key (it can wait for the console), and below (3f) the
  # license when ./license.key doesn't hold it. Every other setting takes its default or the environment's value;
  # .env.example describes each one.
  # The model: one question, its API key, any provider. A key saved in ./model.key next to this script is read
  # instead, as ./license.key is, so a scripted install types no key anywhere and is asked nothing. The provider is
  # told from the key's shape where that is certain (key_provider), and asked only when it isn't. A provider, key or
  # model already in the environment (DATADEX_SEED_LLM_PROVIDER, _API_KEY, _MODEL) is used and not asked for.
  _key_from=""; [ -n "${DATADEX_SEED_LLM_API_KEY:-}" ] && _key_from=environment
  if [ -z "${DATADEX_SEED_LLM_API_KEY:-}" ] && [ -f model.key ]; then
    DATADEX_SEED_LLM_API_KEY="$(tr -d ' \r\n' < model.key)"; _key_from=file
    log "Model key read from ./model.key."
  fi
  ask_secret DATADEX_SEED_LLM_API_KEY "The model's API key for the assistant, hidden as you type (blank: choose a model later in Settings › Assistant)"
  DATADEX_SEED_LLM_PROVIDER="${DATADEX_SEED_LLM_PROVIDER:-}"
  if [ -z "$DATADEX_SEED_LLM_PROVIDER" ] && [ -n "$DATADEX_SEED_LLM_API_KEY" ]; then
    DATADEX_SEED_LLM_PROVIDER="$(key_provider "$DATADEX_SEED_LLM_API_KEY")"
    case "$DATADEX_SEED_LLM_PROVIDER" in
      subscription)
        warn "That is a Claude sign-in token, not an API key, and Terazu doesn't use one: it isn't saved. Choose a model later in Settings › Assistant."
        DATADEX_SEED_LLM_PROVIDER=""; DATADEX_SEED_LLM_API_KEY="" ;;
      "")
        if [ "$_key_from" = environment ] && [ ! -t 0 ]; then
          DATADEX_SEED_LLM_PROVIDER=openai   # a key from the environment alone meant OpenAI before, unasked
        else
          ask DATADEX_SEED_LLM_PROVIDER "Which provider is that key for: openai, deepseek, groq or gemini" ""
        fi
        case "$DATADEX_SEED_LLM_PROVIDER" in
          openai|deepseek|groq|gemini) ;;
          *) warn "Couldn't tell which provider that key is for, so it isn't saved. Choose the model and paste the key in Settings › Assistant."
             DATADEX_SEED_LLM_PROVIDER=""; DATADEX_SEED_LLM_API_KEY="" ;;
        esac ;;
      *) log "The key is for ${DATADEX_SEED_LLM_PROVIDER}, told from its shape." ;;
    esac
  fi
  # Each provider's model as the console offers it first (apps/web/src/chat/helpers.tsx, AccessView.tsx).
  case "$DATADEX_SEED_LLM_PROVIDER" in
    "")       default_model="" ;;
    groq)     default_model="openai/gpt-oss-120b" ;;
    deepseek) default_model="deepseek-flash" ;;
    gemini)   default_model="gemini-3.8-flash" ;;
    *)        default_model="gpt-5.4-mini" ;;
  esac
  # Claude with an Anthropic API key starts on Claude Sonnet 5.6: quicker and cheaper for a first hour. An owner
  # chooses a stronger model for hard questions in Settings › Assistant, and saving it there is enough. Claude Code
  # without a key keeps the default it always had.
  if [ "$DATADEX_SEED_LLM_PROVIDER" = claude_code ] && [ -n "$DATADEX_SEED_LLM_API_KEY" ]; then
    default_model="claude-sonnet-5-6"
  fi
  DATADEX_SEED_LLM_MODEL="${DATADEX_SEED_LLM_MODEL:-$default_model}"
  # The Terazu assistant is part of a new install from the start, serving the workspace the install makes, and idle
  # until a model it can use is chosen. An install made before keeps its own .env, and with it its own choice.
  # ONTOS_ASSISTANT_WORKSPACE= (blank) in the environment installs without it.
  ONTOS_ASSISTANT_WORKSPACE="${ONTOS_ASSISTANT_WORKSPACE-default}"
  # An in-network model endpoint (README "LLM endpoint"): from the environment, or set later in .env.
  DATADEX_OPENAI_RESPONSES_URL="${DATADEX_OPENAI_RESPONSES_URL:-}"; DATADEX_GROQ_URL="${DATADEX_GROQ_URL:-}"
  ONTOS_LICENSE="${ONTOS_LICENSE:-}"
  # Settings › Feedback's "Send to Terazu" writes an email to this address; there is no default (set it in .env).
  ONTOS_SUPPORT_EMAIL="${ONTOS_SUPPORT_EMAIL:-}"
  ONTOS_REGISTRY="${ONTOS_REGISTRY:-}"; ONTOS_VERSION="${ONTOS_VERSION:-}"
  if [ "$MODE" = registry ]; then
    if [ -z "$ONTOS_REGISTRY" ] && [ -n "${SAMPLE_REGISTRY:-}" ]; then  # the kit's own registry and version
      ONTOS_REGISTRY="${SAMPLE_REGISTRY:-}"; ONTOS_VERSION="${ONTOS_VERSION:-${SAMPLE_VERSION:-}}"
    fi
    if [ -z "$ONTOS_REGISTRY" ]; then
      ask _OWNER "GHCR owner (your GitHub username or org)" ""
      [ -n "$_OWNER" ] && ONTOS_REGISTRY="ghcr.io/${_OWNER}/"
    fi
    ask ONTOS_VERSION "Image version to pull" "latest"
  fi
  ONTOS_VERSION="${ONTOS_VERSION:-local}"
  if [ -n "${SAMPLE_REGISTRY:-}" ] && [ "$ONTOS_REGISTRY" = "${SAMPLE_REGISTRY:-}" ]; then
    log "Images: ${ONTOS_REGISTRY}, version ${ONTOS_VERSION}, as .env.example names them."
  fi
  cat > .env <<EOF
POSTGRES_PASSWORD=$POSTGRES_PASSWORD
DATADEX_SECRETS_KEY=$DATADEX_SECRETS_KEY
DATADEX_GATEWAY_TOKEN=$DATADEX_GATEWAY_TOKEN
DATADEX_PORT=$DATADEX_PORT
DATADEX_SEED_LLM_PROVIDER=$DATADEX_SEED_LLM_PROVIDER
DATADEX_SEED_LLM_API_KEY=$DATADEX_SEED_LLM_API_KEY
DATADEX_SEED_LLM_MODEL=$DATADEX_SEED_LLM_MODEL
DATADEX_OPENAI_RESPONSES_URL=$DATADEX_OPENAI_RESPONSES_URL
DATADEX_GROQ_URL=$DATADEX_GROQ_URL
ONTOS_LICENSE=$ONTOS_LICENSE
ONTOS_SUPPORT_EMAIL=$ONTOS_SUPPORT_EMAIL
ONTOS_REGISTRY=$ONTOS_REGISTRY
ONTOS_VERSION=$ONTOS_VERSION
ONTOS_ASSISTANT_WORKSPACE=$ONTOS_ASSISTANT_WORKSPACE
DATADEX_AUDIT_RETENTION_DAYS=400
EOF
  # An address given for this first run (DATADEX_BIND=127.0.0.1: this host only) is kept, so an update, a start and
  # the links printed later use it too, and plain HTTP never opens to the network again by itself.
  # On a Mac a first install answers on the Mac itself only, unless an address was given: a laptop moves between
  # networks, and Docker Desktop would open the console to each of them. Linux keeps its default (a server).
  if [ -z "${DATADEX_BIND:-}" ] && [ "$(uname -s)" = Darwin ]; then
    DATADEX_BIND=127.0.0.1; export DATADEX_BIND
    log "On a Mac, Terazu answers on this Mac only. To open it to your network, set DATADEX_BIND=0.0.0.0 in .env and run ./install.sh --update."
  fi
  [ -z "${DATADEX_BIND:-}" ] || printf 'DATADEX_BIND=%s\n' "$DATADEX_BIND" >> .env
  chmod 600 .env
  log "Wrote .env (secrets generated, mode 600)."
fi

# --- 3b. Backfill secrets (e.g. a copied .env.example with blank or placeholder secrets) ----
# Not for --backup, --restore or --rotate-key: those work with the install's keys as they are.
# The gateway token (ADR 0096) is the in-house MCP gateway's proof that it is the gateway: only the
# control plane holds it (the assistant's gateway runs inside it), so nothing else can pose as the
# gateway or name a user. An install from before it gets one on its next run, whatever the run is
# (the compose file needs it for --backup, --restore and --rotate-key too); nothing else depends on it.
_backfill="DATADEX_GATEWAY_TOKEN"; [ -n "$TASK" ] || _backfill="POSTGRES_PASSWORD DATADEX_SECRETS_KEY DATADEX_GATEWAY_TOKEN"
for _v in $_backfill; do
  eval "_cur=\${$_v:-}"
  if [ -z "$_cur" ] || [ "$_cur" = "change-me" ]; then
    # A .env copied from .env.example beside an existing database: a new password would never open it.
    if [ "$_v" = POSTGRES_PASSWORD ] && data_volume_here; then stop_over_data; fi
    _n=16; [ "$_v" != POSTGRES_PASSWORD ] && _n=32
    _val="$(rand $_n)"; printf -v "$_v" '%s' "$_val"
    env_set "$_v" "$_val"
    log "generated $_v"
  fi
done

# --- 3c. Corporate proxy: CA overlay (TLS-intercepting proxy) ---------------
if [ -n "${ONTOS_CA_BUNDLE:-}" ]; then
  [ -f "$ONTOS_CA_BUNDLE" ] || die "ONTOS_CA_BUNDLE is set but the file does not exist: $ONTOS_CA_BUNDLE"
  FILES="$FILES -f docker-compose.proxy.yml"
  log "Proxy CA overlay on — mounting $ONTOS_CA_BUNDLE into the control plane."
fi
[ -n "${HTTP_PROXY:-}${HTTPS_PROXY:-}" ] && log "Proxy configured — LLM egress routes through it (loopback + internal stay direct)."

# --- 3d. Claude Code setup token: optional Docker secret --------------------
# Local macOS Keychain is not available inside Linux/Nuitka containers. When the operator provides a
# setup token file next to this script, mount it as a Docker secret so it doesn't live in .env or the
# container environment.
if [ -f claude_code_oauth_token ]; then
  FILES="$FILES -f docker-compose.claude-token.yml"
  chmod 600 claude_code_oauth_token 2>/dev/null || true
  log "Claude Code setup-token secret on — mounting ./claude_code_oauth_token into the control plane."
fi

# --- 3d'. Google service account key for Claude on Vertex AI: optional Docker secret -------------
# Same posture as the Claude Code token: the key file lives next to this script, never in .env.
if [ -f google_service_account.json ]; then
  FILES="$FILES -f docker-compose.vertex.yml"
  chmod 600 google_service_account.json 2>/dev/null || true
  log "Google service account key on — mounting ./google_service_account.json for Claude on Vertex AI."
fi

# --- 3d+. The Terazu assistant (ADR 0103 decision 19): on when .env names its workspace ------------
# Its harness runs in its own container, from the control plane's image, and calls the model that
# workspace chose in Settings › Assistant. With the install's Google key on disk, it reads that too.
# A .env this script writes names the workspace it makes (default); the container then waits, quietly,
# until a model it can use is saved there, and starts by itself. A .env that leaves the line blank, as
# every install made before 5 Dec 2026 does, keeps the assistant off: --update never adds the line.
if [ -n "${ONTOS_ASSISTANT_WORKSPACE:-}" ]; then
  FILES="$FILES -f docker-compose.assistant.yml"
  if [ -f google_service_account.json ]; then
    FILES="$FILES -f docker-compose.assistant-vertex.yml"
  fi
  # Said on a first install only. "On" only with a model key in .env: without one the assistant waits for the model a
  # person chooses in Settings › Assistant, and this line never says it answers before that. An update or a start says
  # instead, once the control plane answers, the model the assistant runs on as --status reads it (8. Summary; the
  # second first-hour walk, 6 Dec 2026: this line said "once a model is chosen" on every start, a model chosen or not).
  if [ -z "$TASK" ] && [ "$UPDATE" -eq 0 ] && [ -n "${DATADEX_SEED_LLM_API_KEY:-}" ]; then
    log "Terazu assistant on for workspace '${ONTOS_ASSISTANT_WORKSPACE}' (its log: ./install.sh --logs assistant)."
  elif [ -z "$TASK" ] && [ "$UPDATE" -eq 0 ]; then
    log "Terazu assistant set up for workspace '${ONTOS_ASSISTANT_WORKSPACE}': it answers once a model is chosen in Settings › Assistant (its log: ./install.sh --logs assistant)."
  fi
fi

# --- 3d''. HTTPS in front of the console, with your certificate (ADR 0092) ------------
# With ./tls/tls.crt (PEM, with its chain) and ./tls/tls.key next to this script, an HTTPS proxy
# answers on DATADEX_HTTPS_PORT (443), plain HTTP answers on this host only, and the control plane
# sends HSTS and a Secure cookie (docker-compose.https.yml).
HTTPS_ON=0
if [ -f tls/tls.crt ] || [ -f tls/tls.key ]; then
  if [ ! -f tls/tls.crt ] || [ ! -f tls/tls.key ]; then
    die "HTTPS needs both ./tls/tls.crt and ./tls/tls.key next to install.sh; only one is there."
  fi
  FILES="$FILES -f docker-compose.https.yml"
  chmod 600 tls/tls.key 2>/dev/null || true
  # Kept in .env, so a later `docker compose up` doesn't open plain HTTP to the network again.
  if [ -z "${DATADEX_BIND:-}" ]; then
    DATADEX_BIND=127.0.0.1
    printf '\n# Plain HTTP answers on this host only while HTTPS is on (install.sh, ADR 0092).\nDATADEX_BIND=%s\n' "$DATADEX_BIND" >> .env
    chmod 600 .env
  fi
  export DATADEX_BIND
  HTTPS_ON=1
  log "HTTPS on — the proxy serves ./tls/tls.crt on port ${DATADEX_HTTPS_PORT:-443}; plain HTTP answers on $(case "$DATADEX_BIND" in 0.0.0.0|::|"[::]") echo "every address of this host, as DATADEX_BIND says" ;; *) echo "$DATADEX_BIND only" ;; esac)."
fi

# --- 3e. Operator override (docker-compose.override.yml) --------------------
# Compose auto-merges docker-compose.override.yml ONLY when no -f is passed; install.sh passes an
# explicit -f, so without this an operator's local override (e.g. a ~/.claude credential mount for
# the Claude Code subscription in dev) is silently dropped on every run/update. Include it
# explicitly so it survives install.sh --update instead of needing a manual force-recreate.
if [ -f docker-compose.override.yml ]; then
  FILES="$FILES -f docker-compose.override.yml"
  log "Operator override on — merging docker-compose.override.yml."
fi

# --- 3f. License: a key, or the 14-day trial without one -----------------------
# A key in ./license.key (as Ontos Research sends it) goes into .env, so updates keep it.
if [ -z "${ONTOS_LICENSE:-}" ] && [ -f license.key ]; then
  ONTOS_LICENSE="$(tr -d ' \r\n' < license.key)"
  env_set ONTOS_LICENSE "$ONTOS_LICENSE"
  log "License read from ./license.key into .env."
fi
# A key already in .env stays: ./license.key is read only while .env holds none. When the two differ (a renewed key
# saved in the file), that is said, with what to do, instead of the new key being ignored without a word.
if [ -n "${ONTOS_LICENSE:-}" ] && [ -f license.key ] && [ "$(tr -d ' \r\n' < license.key)" != "$ONTOS_LICENSE" ]; then
  warn "./license.key holds another key than .env, and .env's is the one in use. To use the file's key, blank ONTOS_LICENSE= in .env and run ./install.sh --update."
fi
# Still none, and a person installing at a terminal: asked for, hidden as it is typed, its shape checked; blank starts
# the trial. Never on --update or a maintenance task, and never without a terminal: those go on without a key.
if [ -z "${ONTOS_LICENSE:-}" ] && [ "$UPDATE" -eq 0 ] && [ -z "$TASK" ] && [ -t 0 ]; then
  for _try in 1 2 3; do
    ask_secret ONTOS_LICENSE "License key from Ontos Research, hidden as you type (blank: start the 14-day trial)"
    ONTOS_LICENSE="$(printf '%s' "$ONTOS_LICENSE" | tr -d ' \r\n')"
    if [ -z "$ONTOS_LICENSE" ] || license_shaped "$ONTOS_LICENSE"; then break; fi
    warn "That isn't the shape of a license key (ONTOS-, then two parts joined by a dot). Paste the whole key."
    ONTOS_LICENSE=""
  done
  if [ -n "$ONTOS_LICENSE" ]; then
    env_set ONTOS_LICENSE "$ONTOS_LICENSE"
    log "License saved in .env."
  fi
fi
# No key at all: the control plane runs the 14-day trial, counted from this install's first start, and only an install
# that never had a key gets one (licensing.py). One line says so on a first install; nothing stops. An update or a start
# says the days left in one short line once the control plane answers (8. Summary), as --status does.
if [ -z "${ONTOS_LICENSE:-}" ] && [ -z "$TASK" ] && [ "$UPDATE" -eq 0 ]; then
  log "No license key: Terazu runs a 14-day trial from this install's first start. To add a key later, save it as ./license.key next to this script and run ./install.sh --update. To get one, contact Ontos Research: https://terazu.pages.dev/contact"
fi
export ONTOS_LICENSE

# --- 3g. Backup, restore and a new secrets key (ROADMAP ruling 62, item 8; ADR 0008) ----------
# On an installed Terazu, then exit. The metadata database is the bundled postgres service's; the
# work runs inside the images (pg_dump in postgres, the checks in the control plane's), so this host
# needs only the container engine. The secrets key is never in a backup.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}
psql_admin() { # SQL on stdin, in the postgres service's maintenance database
  # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T postgres sh -c 'psql -X -q -At -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d postgres'
}
postgres_up() {
  # shellcheck disable=SC2086
  $COMPOSE $FILES up -d postgres >/dev/null
  for _ in $(seq 1 40); do
    # shellcheck disable=SC2086
    if $COMPOSE $FILES exec -T postgres sh -c 'pg_isready -q -U "$POSTGRES_USER" -d "$POSTGRES_DB"' >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  die "The bundled Postgres didn't answer. Inspect: $COMPOSE $FILES logs postgres"
}
db_name() { # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T postgres sh -c 'printf %s "$POSTGRES_DB"'
}
manifest_value() { # one field of a manifest written by `main.py backup-manifest` (one key per line)
  sed -n "s/^ *\"$1\": *\"\{0,1\}\([^\",]*\)\"\{0,1\},\{0,1\}$/\1/p" "$2" | head -n 1
}
image_version() { # shellcheck disable=SC2086
  $COMPOSE $FILES run --rm --no-deps -T --entrypoint printenv control-plane ONTOS_VERSION 2>/dev/null | tr -d '\r' || true
}
is_later_release() { # is_later_release A B: both are release versions and A is the later one
  printf '%s' "$1" | grep -Eq '^v?[0-9]+(\.[0-9]+)*$' && printf '%s' "$2" | grep -Eq '^v?[0-9]+(\.[0-9]+)*$' || return 1
  [ "${1#v}" != "${2#v}" ] && [ "$(printf '%s\n%s\n' "${1#v}" "${2#v}" | sort -V | tail -n 1)" = "${1#v}" ]
}
# >>> console-status (scripts/install_one_command_smoke_test.py runs this block)
# The console's address as a browser reaches it: DATADEX_PUBLIC_URL; else the HTTPS address while HTTPS is on (plain
# HTTP then answers on this host only); else http://localhost:<port> when plain HTTP answers on this host only
# (DATADEX_BIND a loopback address, where this host's own name may not reach it: the first-hour walk, 6 Dec 2026);
# else the one address it is published on (DATADEX_BIND any other); else this host's own name and plain HTTP port. The setup link starts with it, and the control plane's setup-link
# command, told the port and the bind by the compose file, makes the same localhost link by itself.
# On a Mac (Docker Desktop: Terazu on the person's own laptop) "this host's own name" is localhost: the Mac's own name
# (a .local name, a DHCP one, a managed laptop's corporate one) may not open even in the Mac's own browser, and
# localhost always does there. An address the person set (DATADEX_PUBLIC_URL, ONTOS_HTTPS_HOST) is used as on Linux.
# >>> own-address (scripts/sample_company_smoke_test.py runs this block alone)
# Plain HTTP's address as this host itself reaches it. Docker publishes it on DATADEX_BIND alone, so 127.0.0.1 answers
# only where that is every address or 127.0.0.1 itself (28 Dec 2026: an install on one network address was asked at
# 127.0.0.1, waited three minutes and printed no setup link). An IPv6 address goes in brackets.
every_address() { case "${DATADEX_BIND:-}" in ""|0.0.0.0|::|"[::]") return 0 ;; esac; return 1; }
here_host() {
  local at="${DATADEX_BIND:-}"
  at="${at#"["}"; at="${at%"]"}"
  case "$at" in
    ""|0.0.0.0|localhost) echo 127.0.0.1 ;;
    ::)  echo "[::1]" ;;
    *:*) echo "[$at]" ;;
    *)   echo "$at" ;;
  esac
}
here_url() { echo "http://$(here_host):${DATADEX_PORT:-8080}"; }
ask_here() { # ask_here SECONDS PATH: what the control plane answers there, never through a proxy
  curl -gsf -m "$1" --noproxy '*' "$(here_url)$2"
}
wait_healthy() {
  for _ in $(seq 1 60); do
    if ask_here 3 /health >/dev/null 2>&1; then return 0; fi
    sleep 3
  done
  return 1
}
# <<< own-address
this_host() {
  if [ "$(uname -s)" = Darwin ]; then echo localhost; else hostname -f 2>/dev/null || hostname; fi
}
setup_link_base() {
  if [ -n "${DATADEX_PUBLIC_URL:-}" ]; then
    echo "${DATADEX_PUBLIC_URL%/}"
  elif [ "${HTTPS_ON:-0}" -eq 1 ]; then
    local port="${DATADEX_HTTPS_PORT:-443}"
    echo "https://${ONTOS_HTTPS_HOST:-$(this_host)}$([ "$port" = 443 ] || echo ":$port")"
  else
    local at
    if every_address; then at="$(this_host)"; else at="$(here_host)"; fi
    case "$at" in 127.0.0.1|"[::1]") at=localhost ;; esac
    echo "http://$at:${DATADEX_PORT:-8080}"
  fi
}
link_assumed() { # the address above is this host's own name (hostname -f), which a browser may not know
  [ -z "${DATADEX_PUBLIC_URL:-}" ] || return 1
  if [ "${HTTPS_ON:-0}" -eq 1 ]; then [ -z "${ONTOS_HTTPS_HOST:-}" ]; return; fi
  every_address || return 1
  # On a Mac it is localhost (this_host), which opens in the Mac's own browser: not a guess there.
  [ "$(uname -s)" != Darwin ]
}
json_text() { # json_text NAME: the text value of NAME in the one-line JSON on stdin (curl is all this host needs)
  sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" | head -n 1
}
assistant_model() { # the model the assistant runs on; "none" while no model it can use is chosen; nothing if unread
  # The control plane writes the assistant's set-up into the shared volume: "ready" once a usable model is saved,
  # "models" the chat's list, the first its default (assistant_install.py).
  # shellcheck disable=SC2016,SC2086
  $COMPOSE $FILES exec -T control-plane sh -c 'if [ -f /shared/assistant/ready ]; then m="$(head -n 1 /shared/assistant/models 2>/dev/null)"; m="${m%%,*}"; m="${m#*=}"; echo "${m:-chosen}"; else echo none; fi' \
    < /dev/null 2>/dev/null | tr -d '\r' | head -n 1 || true
}
license_words() { # license_words JSON: GET /api/v1/license (open without a sign-in) as one plain line
  local state when
  state="$(printf '%s' "$1" | json_text state)"
  when="$(printf '%s' "$1" | json_text expires)"
  case "$state" in
    trial)       printf '%s' "$(printf '%s' "$1" | json_text words)" ;;
    trial_ended) printf '%s A license key is needed to go on: https://terazu.pages.dev/contact' "$(printf '%s' "$1" | json_text words)" ;;
    ok)          printf 'licensed%s' "${when:+, until $when}" ;;
    grace)       printf 'expired%s, in its grace period: renew it at https://terazu.pages.dev/contact' "${when:+ on $when}" ;;
    degraded)    printf 'expired%s: nothing is read from a source until it is renewed (https://terazu.pages.dev/contact)' "${when:+ on $when}" ;;
    "")          printf "couldn't be read" ;;
    *)           printf '%s' "$state" ;;
  esac
}
license_json() { # GET /api/v1/license (open without a sign-in), or nothing when the console doesn't answer
  ask_here 5 /api/v1/license 2>/dev/null || true
}
assistant_words() { # assistant_words [MODEL]: the assistant line --status prints (MODEL: assistant_model's answer, read
  # once by whoever calls; without it, read here). The summary of an install, an update and a start prints the same.
  if [ -z "${ONTOS_ASSISTANT_WORKSPACE:-}" ]; then
    printf 'off on this install (ONTOS_ASSISTANT_WORKSPACE is blank in .env)'; return 0
  fi
  local model
  if [ "$#" -gt 0 ]; then model="$1"; else model="$(assistant_model)"; fi
  case "$model" in
    none)   printf 'no model yet: choose one in Settings › Assistant (./install.sh --logs assistant says why it waits)' ;;
    chosen) printf 'a model is chosen in Settings › Assistant' ;;
    "")     printf "couldn't be read (./install.sh --logs assistant)" ;;
    *)      printf 'runs on %s' "$model" ;;
  esac
}
container_lines() { # each container on a line of its own: its name, its state, since when; plain columns within 100
  # characters (the compose tool's own table runs to 170 and more: the second first-hour walk, 6 Dec 2026). Asked of the
  # tool as a template (Docker Compose v2); a tool that can't answer so returns non-zero, and --status shows its table.
  local raw
  # shellcheck disable=SC2086
  raw="$($COMPOSE $FILES ps -a --format '{{.Name}}|{{.State}}|{{.Status}}' 2>/dev/null)" || return 1
  if [ -z "$(printf '%s' "$raw" | tr -d ' \r\n')" ]; then
    printf '     None is running. ./install.sh --start starts them.\n'; return 0
  fi
  printf '%s\n' "$raw" | tr -d '\r' | awk -F'|' 'NF >= 3 {
    name = $1; state = $2; status = $3; since = ""
    if (status ~ /\(healthy\)/) state = state ", healthy"
    else if (status ~ /\(unhealthy\)/) state = state ", unhealthy"
    else if (status ~ /health: starting/) state = state ", starting"
    if (status ~ /^Up /) { since = status; sub(/^Up /, "", since); sub(/ \(.*$/, "", since); since = "for " since }
    else if (status ~ / ago$/) { since = status; sub(/^[A-Za-z]+ (\([^)]*\) )?/, "", since) }
    since = tolower(since)
    if (length(name) > 30) name = substr(name, 1, 29) "~"
    printf "     %-30s %-20s %s\n", name, state, substr(since, 1, 40)
  }'
}
door_rule_line() { # one line while DATADEX_DOOR_RULE puts the Door's strictest rule on, read from the running control
  # plane (what is in force, not what .env says); a value it doesn't know is the strictest too (door_guard.rule_named)
  local rule
  # shellcheck disable=SC2086
  rule="$($COMPOSE $FILES exec -T control-plane printenv DATADEX_DOOR_RULE < /dev/null 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9' || true)"
  case "$rule" in
    ""|step2) ;;
    *) printf "     Door rule : the strictest (DATADEX_DOOR_RULE): a query's result gives an AI client no cell\n" ;;
  esac
}
status_now() { # --status: a few plain lines first, then each container on a line; --status --full: the compose tool's table
  local health version
  health="$(ask_here 5 /health 2>/dev/null || true)"
  printf '\n  Terazu at %s/operator\n' "$(setup_link_base)"
  if [ -z "$health" ]; then
    printf '     Health    : not answering. If it is stopped, ./install.sh --start starts it; ./install.sh --logs control-plane says why.\n'
  else
    version="$(printf '%s' "$health" | json_text version)"
    printf '     Health    : healthy\n'
    printf '     Version   : %s\n' "${version:-unknown}"
    printf '     License   : %s\n' "$(license_words "$(license_json)")"
    printf '     Assistant : %s\n' "$(assistant_words)"
    door_rule_line
  fi
  printf '\n  Containers:\n'
  if [ "${STATUS_FULL:-0}" -eq 0 ] && container_lines; then
    printf "\n  The compose tool's own table of them: ./install.sh --status --full\n"
  else
    # shellcheck disable=SC2086
    $COMPOSE $FILES ps
  fi
}
# <<< console-status
control_plane_image() { # the control plane's image as the engine holds it now (its id), or nothing
  $ENGINE image inspect --format '{{.Id}}' "${ONTOS_REGISTRY:-}ontos/control-plane:${ONTOS_VERSION:-local}" 2>/dev/null || true
}
confirm() { # confirm <question>: --yes, or a "y" typed at a terminal
  [ "$ASSUME_YES" -eq 1 ] && return 0
  [ -t 0 ] || die "$1 Run again with --yes to go ahead without the question."
  local reply=""
  read -r -p "$(printf '\033[1;36m? \033[0m%s [y/N]: ' "$1")" reply || true
  case "$reply" in y|Y|yes|YES) return 0 ;; esac
  die "Stopped; nothing was changed."
}
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ontos-maintenance.XXXXXX")"
# However this ends: a restored copy that wasn't swapped in is dropped, and a control plane this
# stopped is started again (with the key it had, unless a rotation committed).
SCRATCH_DB=""; STOPPED=0; ROTATING=0; ROTATION_ID=""; NEW_KEY_FILE=""; OLD_KEY_FILE=""
unused_path() { # unused_path BASE SUFFIX: BASE+SUFFIX, or BASE-2+SUFFIX… when that is taken (one second, two runs)
  local path="$1$2" n=1
  while [ -e "$path" ] || [ -e "$path.writing" ]; do n=$((n + 1)); path="$1-$n$2"; done
  printf '%s\n' "$path"
}
write_env_key() { # the key in .env replaced at once: written beside it, then renamed over it
  # --rotate-key's only use of this host's python3, kept as it is: the rotation's recovery rests on this swap.
  python3 - "$1" <<'PY'
import os, re, sys
s = open('.env').read()
with open('.env.writing', 'w') as fh:
    fh.write(re.sub(r'^DATADEX_SECRETS_KEY=.*$', 'DATADEX_SECRETS_KEY=' + sys.argv[1], s, flags=re.M))
os.chmod('.env.writing', 0o600)
os.replace('.env.writing', '.env')
PY
}
rotation_committed() { # 0 this run's rotation committed, 3 it didn't, anything else: can't tell
  # shellcheck disable=SC2086
  $COMPOSE $FILES run --rm --no-deps -T --entrypoint python3 control-plane \
    apps/api/main.py rotation-check "$ROTATION_ID" >/dev/null 2>&1
}
finish() {
  if [ -n "$SCRATCH_DB" ]; then
    printf 'DROP DATABASE IF EXISTS "%s" WITH (FORCE);\n' "$SCRATCH_DB" | psql_admin >/dev/null 2>&1 || true
  fi
  if [ "$ROTATING" -eq 1 ]; then
    # A rotation that didn't say it finished: its audit row, written in its own transaction, says
    # whether it committed. It did: .env gets the new key now. It didn't: nothing changed. The
    # database can't be asked: the control plane stays stopped, with both keys kept.
    local new_key committed=0
    new_key="$(sed -n 's/^DATADEX_SECRETS_KEY=//p' "$NEW_KEY_FILE")"
    rotation_committed || committed=$?
    if [ "$committed" -eq 0 ]; then
      # Compose reads the key from this shell's environment before .env: both get the new one.
      if write_env_key "$new_key"; then
        export DATADEX_SECRETS_KEY="$new_key"
        rm -f "$NEW_KEY_FILE"
        warn "The rotation committed before it was cut short: every secret is sealed with the new key, and .env has it now."
      else
        STOPPED=0
        warn "Every secret is sealed with the new key in $NEW_KEY_FILE, and .env couldn't take it: put it in .env as DATADEX_SECRETS_KEY, then start the control plane."
      fi
    elif [ "$committed" -eq 3 ]; then
      rm -f "$NEW_KEY_FILE" "$OLD_KEY_FILE"
      warn "The rotation didn't commit, so it changed nothing: the key in .env is still the one in use."
    else
      STOPPED=0
      warn "Couldn't ask the database whether the rotation committed. The control plane stays stopped; the keys are in $OLD_KEY_FILE (before) and $NEW_KEY_FILE (new). Ask it: $COMPOSE $FILES run --rm --no-deps -T --entrypoint python3 control-plane apps/api/main.py rotation-check $ROTATION_ID (committed: put the new key in .env; didn't: start the control plane as it is)."
    fi
  fi
  if [ "$STOPPED" -eq 1 ]; then
    # shellcheck disable=SC2086
    $COMPOSE $FILES up -d control-plane >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK"
}
trap finish EXIT

backup_now() { # the backup's path on stdout; progress on stderr
  local dir stamp db sha size out
  dir="${BACKUP_DIR:-$SCRIPT_DIR/backups}"
  mkdir -p "$dir" && chmod 700 "$dir" 2>/dev/null || true
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  postgres_up
  db="$(db_name)"
  log "Dumping the metadata database ($db)…" >&2
  # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T postgres sh -c 'pg_dump -Fc -U "$POSTGRES_USER" -d "$POSTGRES_DB"' > "$WORK/metadata.dump" \
    || die "pg_dump failed. Inspect: $COMPOSE $FILES logs postgres"
  sha="$(sha256_of "$WORK/metadata.dump")"
  size="$(wc -c < "$WORK/metadata.dump" | tr -d ' ')"
  log "Writing its manifest from the dump itself (every table's rows, the audit trail's head)…" >&2
  # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T postgres pg_restore -a -f - < "$WORK/metadata.dump" \
    | $COMPOSE $FILES run --rm --no-deps -T --entrypoint python3 control-plane apps/api/main.py backup-manifest \
        --sha256 "$sha" --bytes "$size" --database "$db" > "$WORK/manifest.json" \
    || die "Couldn't write the backup's manifest."
  out="$(unused_path "$dir/ontos-backup-$stamp" .tar)"  # never over an earlier backup
  # Mode 600 from its first byte (umask 077), and named as a backup only once it is whole.
  # COPYFILE_DISABLE: macOS's tar would add ._ entries for the files' extended attributes.
  ( umask 077; COPYFILE_DISABLE=1 tar -C "$WORK" -cf "$out.writing" manifest.json metadata.dump ) \
    || { rm -f "$out.writing"; die "Couldn't write the backup file in $dir."; }
  mv "$out.writing" "$out"
  chmod 600 "$out"
  rm -f "$WORK/metadata.dump" "$WORK/manifest.json"
  printf '%s\n' "$out"
}

support_bundle_now() { # the support bundle's path on stdout; progress on stderr
  local dir stamp out
  dir="${BACKUP_DIR:-$SCRIPT_DIR/support}"
  mkdir -p "$dir" && chmod 700 "$dir" 2>/dev/null || true
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  postgres_up
  log "Reading counts and timings from the metadata database (read only)${SUPPORT_NAMES:+, with names}…" >&2
  out="$(unused_path "$dir/ontos-support-$stamp" .json)"
  # The control plane's image, not the running control plane: a bundle can be made while it won't start.
  # shellcheck disable=SC2086
  ( umask 077; $COMPOSE $FILES run --rm --no-deps -T --entrypoint python3 control-plane apps/api/main.py \
      support-bundle ${SUPPORT_NAMES:-} > "$out.writing" ) \
    || { rm -f "$out.writing"; die "Couldn't write the support bundle. Inspect: $COMPOSE $FILES logs postgres"; }
  mv "$out.writing" "$out"
  chmod 600 "$out"
  printf '%s\n' "$out"
}

restore_from() {
  local file="$1" want have then_v now_v db stamp scratch kept
  [ -f "$file" ] || die "No backup at $file."
  # 1. The archive is the one the manifest describes, from a Terazu no newer than this one.
  tar -C "$WORK" -xf "$file" manifest.json metadata.dump 2>/dev/null \
    || die "$file isn't a Terazu backup: it holds no manifest.json and metadata.dump. Nothing was touched."
  want="$(manifest_value sha256 "$WORK/manifest.json")"
  have="$(sha256_of "$WORK/metadata.dump")"
  [ -n "$want" ] && [ "$want" = "$have" ] \
    || die "The backup's dump doesn't match its manifest (its SHA-256 is $have; the manifest says ${want:-none}): it was changed or damaged. Nothing was touched."
  then_v="$(manifest_value ontos_version "$WORK/manifest.json")"
  now_v="$(image_version)"
  if is_later_release "$then_v" "$now_v"; then
    die "This backup is from Terazu $then_v, newer than this one ($now_v): restore it with $then_v or later. Nothing was touched."
  fi
  postgres_up
  db="$(db_name)"
  stamp="$(date -u +%Y%m%d_%H%M%S)"  # lower case: a database name nobody has to quote
  scratch="${db}_restore_${stamp}"
  kept="${db}_before_restore_${stamp}"
  # 2. Say what it replaces, and ask.
  cat >&2 <<EOF

  The backup: made $(manifest_value created_at "$WORK/manifest.json") by Terazu ${then_v:-unknown}, $(manifest_value workspaces "$WORK/manifest.json") workspace(s), $(manifest_value users "$WORK/manifest.json") account(s), $(manifest_value audit_events "$WORK/manifest.json") audit record(s).
  It replaces the database in use ($db). That one is kept, renamed $kept, until you remove it.
  The control plane stops meanwhile.

EOF
  confirm "Restore this backup?"
  # 3. Restore it into a new database beside the one in use, with the control plane stopped.
  # shellcheck disable=SC2086
  $COMPOSE $FILES stop control-plane >/dev/null
  STOPPED=1
  printf 'CREATE DATABASE "%s";\n' "$scratch" | psql_admin >/dev/null || die "Couldn't make a database to restore into."
  SCRATCH_DB="$scratch"
  log "Restoring into ${scratch}…"
  # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T postgres sh -c 'pg_restore -U "$POSTGRES_USER" -d "$1" --no-owner --exit-on-error' sh "$scratch" < "$WORK/metadata.dump" \
    || die "pg_restore failed (above). The database in use is untouched and the control plane is back."
  # 4. Check it there: the backup's row counts, the key opens its secrets, this version's
  #    migrations, and the audit trail verifies through the backup's head.
  # The address goes through the environment (-e NAME), never the command line other users can read.
  # shellcheck disable=SC2086
  if ! DATABASE_URL="postgresql://datadex:${POSTGRES_PASSWORD}@postgres:5432/$scratch" \
      $COMPOSE $FILES run --rm --no-deps -T -e DATABASE_URL --entrypoint python3 control-plane \
      apps/api/main.py restore-check - < "$WORK/manifest.json"; then
    die "The restored copy didn't check out (above), so it replaced nothing: the database in use is untouched and the control plane is back."
  fi
  # 5. The restored copy takes the name in use, the one it replaces kept beside it: both renames in one
  #    transaction, so a failure leaves both as they were (the trap then drops the copy).
  printf "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname IN ('%s', '%s') AND pid <> pg_backend_pid();\n" \
      "$db" "$scratch" | psql_admin >/dev/null || true
  printf 'BEGIN;\nALTER DATABASE "%s" RENAME TO "%s";\nALTER DATABASE "%s" RENAME TO "%s";\nCOMMIT;\n' \
      "$db" "$kept" "$scratch" "$db" | psql_admin >/dev/null \
    || die "Couldn't swap the restored copy in (above). Nothing was renamed: the database in use is untouched, and the copy is dropped."
  SCRATCH_DB=""
  # The bundled agent's enrollment token is on the shared volume, not in the database: a backup from
  # another install (or from before the agent enrolled) doesn't know it, so the agent enrolls again.
  local reenroll=0
  # shellcheck disable=SC2086
  if ! $COMPOSE $FILES run --rm --no-deps -T --entrypoint python3 control-plane \
      apps/api/main.py agent-token-check /shared/agent.env >/dev/null 2>&1; then
    # shellcheck disable=SC2086
    $COMPOSE $FILES run --rm --no-deps -T --entrypoint rm control-plane -f /shared/agent.env >/dev/null 2>&1 || true
    reenroll=1
    log "The bundled agent enrolls again: the restored database doesn't know its token."
  fi
  log "Starting the stack on the restored database…"
  # shellcheck disable=SC2086
  $COMPOSE $FILES up -d >/dev/null
  STOPPED=0
  if [ "$reenroll" -eq 1 ]; then
    # shellcheck disable=SC2086
    $COMPOSE $FILES up -d --force-recreate --no-deps secure-agent >/dev/null
  fi
  wait_healthy || warn "The control plane isn't healthy yet. Inspect: $COMPOSE $FILES logs control-plane"
  cat <<EOF

  ✅ Restored the backup of $(manifest_value created_at "$WORK/manifest.json").
     The database it replaced is kept as $kept. When you're sure, remove it:
       $COMPOSE $FILES exec postgres dropdb -U datadex $kept

EOF
}

rotate_key() {
  local backup stamp new_key old_file
  [ -n "${DATADEX_SECRETS_KEY:-}" ] && [ "${DATADEX_SECRETS_KEY}" != "change-me" ] \
    || die "There is no secrets key in .env to rotate from: secrets are stored in plaintext. Set DATADEX_SECRETS_KEY and run ./install.sh --update; Terazu encrypts them at start."
  # The new key reaches .env through this host's python3 (write_env_key), after the database already holds it: a python3
  # that doesn't run (none installed, or on a Mac Apple's stand-in until its command line tools are) is found here,
  # before anything changes, instead of leaving the new key in a file beside .env for a person to move by hand.
  python3 -c '' >/dev/null 2>&1 \
    || die "--rotate-key needs python3 on this machine to write the new key into .env, and python3 doesn't run here. Install it (on a Mac: xcode-select --install), then run this again. Nothing was changed."
  cat >&2 <<EOF

  This takes a backup, stops the control plane for about a minute, seals every stored secret
  (connection settings, model keys, sign-in and MFA secrets, waiting agent tasks) with a new key in
  one transaction, writes the new key to .env and starts the control plane again.

EOF
  confirm "Rotate the secrets key?"
  log "Backing up first, under the key in use…"
  backup="$(backup_now)"
  log "Backup: $backup"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  new_key="$(rand 32)"
  # Both keys on disk, mode 600, before anything changes: the old one for the backup just taken,
  # the new one until .env holds it, so no state of the database is ever without its key.
  old_file="$(unused_path "$SCRIPT_DIR/.env.key-before-$stamp" "")"  # never over an earlier backup's key
  NEW_KEY_FILE="$(unused_path "$SCRIPT_DIR/.env.key-new-$stamp" "")"
  ( umask 077; printf 'DATADEX_SECRETS_KEY=%s\n' "$DATADEX_SECRETS_KEY" > "$old_file"
    printf 'DATADEX_SECRETS_KEY=%s\n' "$new_key" > "$NEW_KEY_FILE" )
  OLD_KEY_FILE="$old_file"
  # The run's id goes in the rotation's audit row, so the database can say whether this run committed.
  ROTATION_ID="$stamp-$(rand 8)"
  # shellcheck disable=SC2086
  $COMPOSE $FILES stop control-plane >/dev/null
  STOPPED=1
  ROTATING=1
  export DATADEX_SECRETS_KEY_NEW="$new_key" DATADEX_ROTATION_ID="$ROTATION_ID"
  # Any failure, a refusal included, goes to the trap: an exit status can't prove nothing committed
  # (its output may be what failed), so the trap asks the database.
  local code=0
  # shellcheck disable=SC2086
  $COMPOSE $FILES run --rm --no-deps -T -e DATADEX_SECRETS_KEY_NEW -e DATADEX_ROTATION_ID --entrypoint python3 \
      control-plane apps/api/main.py rotate-secrets-key || code=$?
  [ "$code" -eq 0 ] || die "The rotation stopped (exit $code; a refusal says why above)."
  unset DATADEX_SECRETS_KEY_NEW DATADEX_ROTATION_ID
  write_env_key "$new_key"
  export DATADEX_SECRETS_KEY="$new_key"  # compose reads it from here before .env
  # Only now, with .env and this shell both holding the new key, is the trap's recovery done with.
  ROTATING=0
  rm -f "$NEW_KEY_FILE"
  # shellcheck disable=SC2086
  $COMPOSE $FILES up -d control-plane >/dev/null
  STOPPED=0
  wait_healthy || warn "The control plane isn't healthy yet. Inspect: $COMPOSE $FILES logs control-plane"
  # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T control-plane python3 apps/api/main.py secrets-check \
    || warn "The new key doesn't open every stored secret (above). The old key is in $old_file."
  cat <<EOF

  ✅ Every stored secret is sealed with the new key, which is in .env.
     The backup taken first ($backup) holds secrets sealed with the old key. The old key is in
     $old_file (mode 600): keep it with that backup, where you keep keys, or delete both.

EOF
}

# >>> sample-company (scripts/sample_company_smoke_test.py runs this block)
# The made-up sample company, Meridian Retail (its guide: docs/the-sample-company.md in the kit, docs/guides/ in the
# repository): loaded or removed by a command inside the running control plane, which asks nothing and says what it
# did. Never part of an install or an update by itself.
sample_company() { # sample_company load|remove
  if ! ask_here 5 /health >/dev/null 2>&1; then
    die "Terazu isn't running here, and the sample needs it running. Start it with ./install.sh --start, then run this again."
  fi
  # The guide's path goes with it, as this folder has it: the command runs in the control plane and can't tell.
  # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T -e "ONTOS_SAMPLE_GUIDE=$(sample_guide)" control-plane python3 apps/api/main.py "sample-$1" < /dev/null \
    || die "The sample command stopped (above, why). Its log: ./install.sh --logs control-plane"
}
sample_guide() { # the sample's guide where this folder has it: the kit's docs/, the repository's docs/guides/, else its name
  if [ -f "${SCRIPT_DIR:-.}/docs/the-sample-company.md" ]; then echo "docs/the-sample-company.md"
  elif [ -f "${SCRIPT_DIR:-.}/../docs/guides/the-sample-company.md" ]; then echo "docs/guides/the-sample-company.md"
  else echo "the-sample-company.md"
  fi
}
# <<< sample-company

if [ -n "$TASK" ]; then
  case "$TASK" in
    backup)
      out="$(backup_now)"
      cat <<EOF

  ✅ Backup: $out
     The secrets key is not in it. Keep DATADEX_SECRETS_KEY from .env somewhere apart from the
     backups: a restore needs it, and anyone holding both could read the stored secrets.

EOF
      ;;
    restore) restore_from "$RESTORE_FILE" ;;
    # A plain "docker compose logs" reads the base file only and knows no service an overlay adds (the assistant):
    # this names the same files the install runs with.
    logs)
      case "$LOG_SERVICE" in ""|*[!a-z0-9-]*) [ -z "$LOG_SERVICE" ] || die "--logs takes a service's name: assistant, control-plane, secure-agent or postgres." ;; esac
      $COMPOSE $FILES logs --tail "${ONTOS_LOG_LINES:-100}" $LOG_SERVICE
      ;;
    rotate-key) rotate_key ;;
    sample) sample_company load ;;
    # The same files the install runs with, so the assistant's container (an overlay) is seen and stopped too.
    status) status_now ;;
    stop)
      # shellcheck disable=SC2086
      $COMPOSE $COMPOSE_QUIET $FILES down
      log "Stopped. Every byte of data is kept. Start it again with ./install.sh --start."
      ;;
    sample-remove) sample_company remove ;;
    # A new setup link, by the rule the install's first one follows (setup_link_base); the control plane's own
    # command (setup-link) still works as it did, and says so when an account already exists.
    setup-link)
      if ! ask_here 5 /health >/dev/null 2>&1; then
        die "Terazu isn't running here, and a setup link needs it running. Start it with ./install.sh --start, then run this again."
      fi
      _base="$(setup_link_base)"
      # shellcheck disable=SC2086
      $COMPOSE $FILES exec -T control-plane python3 apps/api/main.py setup-link --base-url "$_base" < /dev/null || exit $?
      if link_assumed; then
        printf "If the link doesn't open, put your address for this host in place of %s (or set DATADEX_PUBLIC_URL in .env, then ./install.sh --update).\n" "$_base"
      fi
      ;;
    support-bundle)
      out="$(support_bundle_now)"
      names_said=""
      [ -n "${SUPPORT_NAMES:-}" ] && names_said="; as you asked, it also names connections, schemas, tables and hosts"
      cat <<EOF

  ✅ Support bundle: $out
     Email it to Terazu's support. It holds counts, kinds and timings: no value from your data, no
     SQL, no question or answer, no person, key or token${names_said}.
     It's plain JSON, so read it before you send it (deploy/README.md, "The support bundle").

EOF
      ;;
  esac
  exit 0
fi

# --- 4. LLM reachability preflight ------------------------------------------
# Not on --start: it starts what is there and reaches out to nothing.
if [ "$SKIP_PREFLIGHT" -eq 0 ] && [ "$START" -eq 0 ] && [ -n "${DATADEX_SEED_LLM_API_KEY:-}" ]; then
  probe=""; with_key=1
  case "${DATADEX_SEED_LLM_PROVIDER:-openai}" in
    openai|groq)
      if [ -n "${DATADEX_OPENAI_RESPONSES_URL:-}${DATADEX_GROQ_URL:-}" ]; then
        probe="${DATADEX_OPENAI_RESPONSES_URL:-$DATADEX_GROQ_URL}"
      elif [ "${DATADEX_SEED_LLM_PROVIDER:-openai}" = "groq" ]; then
        probe="https://api.groq.com/openai/v1/models"
      else
        probe="https://api.openai.com/v1/models"
      fi ;;
    # Any other provider's host is only asked whether it answers: its key is sent nowhere from here.
    claude_code) probe="https://api.anthropic.com/v1/models"; with_key=0 ;;
    deepseek)    probe="https://api.deepseek.com/models"; with_key=0 ;;
    gemini)      probe="https://generativelanguage.googleapis.com/v1beta/models"; with_key=0 ;;
  esac
fi
if [ -n "${probe:-}" ]; then
  log "Preflight: probing LLM endpoint…"
  if [ "$with_key" -eq 1 ]; then
    code="$(curl -sS -o /dev/null -m 8 -w '%{http_code}' -H "Authorization: Bearer ${DATADEX_SEED_LLM_API_KEY}" "$probe" 2>/dev/null || echo 000)"
  else
    code="$(curl -sS -o /dev/null -m 8 -w '%{http_code}' "$probe" 2>/dev/null || echo 000)"
  fi
  if [ "$code" = "000" ]; then
    warn "LLM endpoint NOT reachable from this host ($probe)."
    warn "If egress is blocked, set DATADEX_OPENAI_RESPONSES_URL / DATADEX_GROQ_URL to an in-network endpoint in .env."
    warn "Continuing anyway (re-run with --skip-preflight to silence)."
  else
    log "LLM endpoint reachable (HTTP $code)."
  fi
fi

# --- 5. Offline: load images ------------------------------------------------
# --start downloads, loads and builds nothing (5, 5b, 5c): it runs the images this machine has. An update says
# "updated" only when the control plane's image changed (its id before and after; the same tag pulled again is the same).
IMAGE_BEFORE=""
[ "$UPDATE" -eq 1 ] && [ "$START" -eq 0 ] && IMAGE_BEFORE="$(control_plane_image)"
if [ "$MODE" = offline ] && [ "$START" -eq 0 ]; then
  [ -f images.tar.gz ] || die "offline mode but images.tar.gz not found next to this script."
  log "Loading pre-built images ($ENGINE load)…"
  $ENGINE load -i images.tar.gz >/dev/null
fi

# --- 5b. Registry: pull images ----------------------------------------------
# On an ARM machine (a Mac with Apple Silicon, or Linux) a version built only for Intel and AMD has no build to pull, and
# the engine says only "no matching manifest". Told for certain, after a download fails, from the registry's own list of
# builds for the control plane's image: it is a list, and none in it is arm64. Anything else (no list, not readable,
# or the engine isn't arm64) leaves the download's tries as they are.
no_build_for_this_processor() {
  local list
  [ "$($ENGINE version --format '{{.Server.Arch}}' 2>/dev/null)" = arm64 ] || return 1
  list="$($ENGINE manifest inspect "${ONTOS_REGISTRY:-}ontos/control-plane:${ONTOS_VERSION:-local}" 2>/dev/null)" || return 1
  printf '%s' "$list" | grep -q '"manifests"' || return 1
  ! printf '%s' "$list" | grep -Eq '"architecture": *"arm64"'
}
if [ "$MODE" = registry ] && [ "${START:-0}" -eq 0 ]; then
  [ -n "${ONTOS_REGISTRY:-}" ] || die "registry mode needs ONTOS_REGISTRY in .env (e.g. ghcr.io/<owner>/)."
  log "Pulling images from ${ONTOS_REGISTRY}…"
  # A download that is cut off is tried again (6 Dec 2026, the first real install: the registry reset a layer's
  # download twice in a row). The engine keeps the layers that arrived, so each try goes on from there.
  pulled=0
  for pull_try in 1 2 3; do
    # shellcheck disable=SC2086
    if $COMPOSE $COMPOSE_QUIET $FILES pull; then pulled=1; break; fi
    if [ "$ENGINE" = docker ] && no_build_for_this_processor; then
      die "Version ${ONTOS_VERSION:-local} has no build for $(arm_machine). Install Terazu on a Linux machine with an Intel or AMD processor, or set ONTOS_VERSION in .env to a version built for this one, then run ./install.sh --update."
    fi
    if [ "$pull_try" -lt 3 ]; then
      warn "The download did not go through (try $pull_try of 3). Trying again; what already arrived is kept."
      sleep 5
    fi
  done
  [ "$pulled" -eq 1 ] || die "Pull failed three times. Run ./install.sh again when the network is steady: it goes on from where it stopped. If the packages are private: $ENGINE login ghcr.io -u <user>"
fi

# --- 5c. Build mode: build the images now, so the step below can run them ----
if [ "$MODE" = build ] && [ -n "$BUILD_FLAG" ] && [ "$START" -eq 0 ]; then
  log "Building images (the first build compiles the console + pulls base images — a few minutes)…"
  # shellcheck disable=SC2086
  $COMPOSE $FILES build
fi

# --- 5d. The images run as uid 10001 (ADR 0092) ------------------------------
# Files mounted into the containers must be readable by that uid: on Linux a mounted file keeps its
# owner and mode from this host, so the secrets and certificate next to this script are handed to it.
# An install from before the images ran as that uid left the shared seed volume owned by root; its
# owner is set once more on every update (a few small files).
own_for_containers() {
  [ "$(uname -s)" = Linux ] || return 0   # Docker Desktop maps a mounted file's owner itself
  local f image="${ONTOS_REGISTRY:-}ontos/control-plane:${ONTOS_VERSION:-local}"
  for f in "$@"; do
    [ -e "$f" ] || continue
    # Set from inside a container, so the owner is uid 10001 as the containers see it: under rootless
    # Docker or Podman that is another uid on this host, and only the engine knows which.
    $ENGINE run --rm --user 0 --entrypoint chown -v "$SCRIPT_DIR/$f:/target:z" "$image" -R 10001:10001 /target >/dev/null 2>&1 \
      || warn "Couldn't hand ./$f to uid 10001, the containers' user. If a container can't read it, run: $ENGINE run --rm --user 0 --entrypoint chown -v $SCRIPT_DIR/$f:/target $image -R 10001:10001 /target"
  done
}
own_for_containers claude_code_oauth_token google_service_account.json tls/tls.crt tls/tls.key siem
if [ "$UPDATE" -eq 1 ] && [ "$START" -eq 0 ]; then
  # shellcheck disable=SC2086
  $COMPOSE $FILES run --rm --no-deps --user 0 --entrypoint chown control-plane -R 10001:10001 /shared >/dev/null \
    || warn "Couldn't set the shared seed volume's owner to uid 10001; if the agent can't read its token, run: $COMPOSE $FILES run --rm --no-deps --user 0 --entrypoint chown control-plane -R 10001:10001 /shared"
fi

# --- 6. Start ----------------------------------------------------------------
log "Starting the stack…"
# A start that fails says why (6 Dec 2026, the first real install): the engine's own last line names only the container
# that isn't healthy, so the control plane's last lines are shown with it, and the one command that reads more.
# shellcheck disable=SC2086
if ! $COMPOSE $COMPOSE_QUIET $FILES up -d $FORCE_RECREATE; then
  warn "Terazu did not start. The control plane's last lines:"
  # shellcheck disable=SC2086
  $COMPOSE $FILES logs --no-log-prefix --tail 12 control-plane 2>&1 | sed 's/^/    /' >&2 || true
  # Docker Desktop mounts only the folders it shares (by default these five) and refuses any other with "mounts
  # denied"; the containers mount files from this folder. Said only on a Mac, and only for a folder outside them.
  if [ "$(uname -s)" = Darwin ]; then
    case "${SCRIPT_DIR:-$PWD}" in
      /Users/*|/Volumes/*|/private/*|/tmp/*|/var/folders/*) ;;
      *) warn "This folder is outside the ones Docker Desktop shares by default (/Users, /Volumes, /private, /tmp, /var/folders). If the error above says \"mounts denied\", add ${SCRIPT_DIR:-$PWD} in Docker Desktop's Settings › Resources › File sharing." ;;
    esac
  fi
  die "Nothing was removed. Read more with ./install.sh --logs control-plane, and run ./install.sh --$([ "${START:-0}" -eq 1 ] && echo start || echo update) to try again."
fi

# --- 7. Wait for health -----------------------------------------------------
url="$(here_url)/health"
log "Waiting for the control plane at ${url} …"
healthy=0
wait_healthy && healthy=1
[ "$healthy" -eq 1 ] && log "Control plane healthy." || warn "Control plane not healthy yet. Inspect: $COMPOSE $FILES logs control-plane"

# --- 7b. The first owner's setup link (ROADMAP ruling 61) --------------------
# Sign-in is on from the first start; until someone has an account, the console makes one only
# from this one-time link. Once an account exists the command says so and prints nothing.
# The link's address: setup_link_base (above). The command prints the link, and a second one for a browser on this
# machine ("On this machine: ") when that is another address.
SETUP_LINK=""; SETUP_LOCAL=""; LINK_BASE="$(setup_link_base)"
LINK_ASSUMED=0; link_assumed && LINK_ASSUMED=1
if [ "$healthy" -eq 1 ]; then
  # shellcheck disable=SC2086
  _said="$($COMPOSE $FILES exec -T control-plane python3 apps/api/main.py setup-link --base-url "$LINK_BASE" < /dev/null 2>/dev/null || true)"
  SETUP_LINK="$(printf '%s\n' "$_said" | sed -n 's|^\(https\{0,1\}://.*\)$|\1|p' | head -n 1)"
  SETUP_LOCAL="$(printf '%s\n' "$_said" | sed -n 's/^On this machine: //p' | head -n 1)"
fi

# --- 7c. Can the agent get out? (founder, 8 Nov 2026: fail loudly on proxy issues) -------------------
# One request from the secure agent's own container to the model's host, and to Google's sign-in and the BigQuery
# API when this install names Google (5 Dec 2026: no FAIL lines for a source the install doesn't have), through
# HTTPS_PROXY when it is set — the same settings its reads use. Printed, never fatal: a host the agent can't reach
# is said here, with the .env lines that fix it, instead of as a discovery that never ends. The agent checks again each time it starts, and the console's agent card says so.
# >>> egress-check (scripts/agent_egress_smoke_test.py runs this block)
egress_model_url() { # the model host this install calls, from .env (Settings › Assistant may choose another later)
  if [ -n "${DATADEX_CUSTOM_LLM_URL:-}" ]; then echo "$DATADEX_CUSTOM_LLM_URL"; return; fi
  case "$(printf '%s' "${DATADEX_LLM_PROVIDER:-${DATADEX_SEED_LLM_PROVIDER:-}}" | tr '[:upper:]' '[:lower:]')" in
    openai)        echo "${DATADEX_OPENAI_RESPONSES_URL:-https://api.openai.com/}" ;;
    groq)          echo "${DATADEX_GROQ_URL:-https://api.groq.com/}" ;;
    deepseek)      echo "${DATADEX_DEEPSEEK_URL:-https://api.deepseek.com/}" ;;
    gemini)        echo "${DATADEX_GEMINI_URL:-https://generativelanguage.googleapis.com/}" ;;
    claude_code)   echo "${DATADEX_ANTHROPIC_URL:-https://api.anthropic.com/}" ;;
    claude_vertex) echo "${DATADEX_VERTEX_BASE_URL:-https://aiplatform.googleapis.com/}" ;;
  esac
}
egress_names_google() { # this install uses Google: its Vertex AI key file, a Vertex project or region, or Claude on Vertex AI
  [ -f google_service_account.json ] && return 0
  [ -n "${ANTHROPIC_VERTEX_PROJECT_ID:-}${CLOUD_ML_REGION:-}" ] && return 0
  [ "$(printf '%s' "${DATADEX_LLM_PROVIDER:-${DATADEX_SEED_LLM_PROVIDER:-}}" | tr '[:upper:]' '[:lower:]')" = claude_vertex ]
}
egress_bigquery_connections() { # how many BigQuery connections this install holds (nothing: it can't be told)
  # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T postgres sh -c 'psql -X -q -At -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT COUNT(*) FROM connections WHERE type = '"'"'bigquery'"'"' AND archived_at IS NULL"' \
    < /dev/null 2>/dev/null | tr -d ' \r\n' || true
}
egress_check() {
  local args=() model out proxy_host
  # Google's sign-in and the BigQuery API only when this install names Google. A BigQuery connection's hosts the
  # agent checks by itself once the connection is assigned to it, and its card says what it reaches. Where nothing
  # names Google, nothing is said of it (the second first-hour walk, 6 Dec 2026); where a BigQuery connection exists
  # without a Google key here, one line says who checks its hosts.
  if egress_names_google; then
    args+=(--host oauth2.googleapis.com --host bigquery.googleapis.com)
  else
    case "$(egress_bigquery_connections)" in
      ""|0) ;;
      *) log "Google's hosts aren't checked here: the agent checks them itself for each BigQuery connection assigned to it (Settings › Agents)." ;;
    esac
  fi
  model="$(egress_model_url)"
  [ -n "$model" ] && args+=(--url "$model")
  [ "${#args[@]}" -gt 0 ] || return 0
  log "Checking that the secure agent can reach the hosts it needs${HTTPS_PROXY:+ (through the proxy in HTTPS_PROXY)}…"
  # shellcheck disable=SC2086
  out="$($COMPOSE $FILES exec -T secure-agent python3 agent.py egress-check "${args[@]}" 2>/dev/null)" || out=""
  if [ -z "$out" ]; then
    warn "Couldn't run the egress check in the agent's container (an agent older than the check, or not started). Its log says what it reaches: $COMPOSE $FILES logs secure-agent | grep egress"
    return 0
  fi
  printf '%s\n' "$out" | sed 's/^/     /'
  grep -q '^  FAIL' <<<"$out" || { log "The agent reaches every host it needs."; return 0; }
  proxy_host="${HTTPS_PROXY:-${HTTP_PROXY:-}}"; proxy_host="${proxy_host##*://}"; proxy_host="${proxy_host##*@}"; proxy_host="${proxy_host%/}"
  warn "The agent can't reach every host it needs; what it reads there will fail until it can. To fix it, in .env:"
  if grep -q '407 Proxy Authentication Required' <<<"$out"; then
    printf '     HTTPS_PROXY=http://<user>:<password>@%s\n     HTTP_PROXY=http://<user>:<password>@%s\n' "$proxy_host" "$proxy_host" >&2
    printf '     (the proxy wants a login; percent-encode anything in it that is not a letter or digit: %%40 for @, %%24 for $)\n' >&2
  elif grep -q 'TLS handshake' <<<"$out"; then
    printf '     ONTOS_CA_BUNDLE=/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem   # RHEL, or /etc/ssl/certs/ca-certificates.crt\n' >&2
    printf "     (a CA bundle holding the proxy's root certificate: the proxy inspects TLS)\n" >&2
  elif [ -z "$proxy_host" ]; then
    printf '     HTTPS_PROXY=http://<proxy-host>:<port>\n     HTTP_PROXY=http://<proxy-host>:<port>\n' >&2
    printf '     (if this host reaches the internet only through a proxy)\n' >&2
  else
    printf '     HTTPS_PROXY=http://%s   # check it: the line above says what the proxy answered\n' "$proxy_host" >&2
    printf '     NO_PROXY=<hosts the agent reaches directly>\n' >&2
  fi
  warn "Then run ./install.sh --update. This check never stops the install."
}
# <<< egress-check
[ "$healthy" -eq 1 ] && egress_check

# --- 8. Summary -------------------------------------------------------------
# >>> summary (scripts/install_one_command_smoke_test.py runs this block)
# "Updated" only when the update changed the control plane's image; an update that changed nothing, and --start, say
# "started". Can't tell (the engine didn't say): "updated", as before.
IMAGE_AFTER=""
[ "$UPDATE" -eq 1 ] && [ "$START" -eq 0 ] && IMAGE_AFTER="$(control_plane_image)"
if [ "$START" -eq 1 ]; then said="is started."
elif [ "$UPDATE" -eq 0 ]; then said="is up."
elif [ -z "$IMAGE_AFTER" ] || [ "$IMAGE_BEFORE" != "$IMAGE_AFTER" ]; then said="is updated."
else said="is started. It was already up to date."
fi
# No model yet (6 Dec 2026, the first-hour walk: the install never said the chat needs one): only when .env gave no
# model key and the assistant's set-up isn't ready; a model saved in Settings › Assistant since makes it ready.
# The model is read once, from where --status reads it (assistant_model), and said as --status says it.
NO_MODEL=0; MODEL_NOW=""
if [ "$healthy" -eq 1 ] && [ -n "${ONTOS_ASSISTANT_WORKSPACE:-}" ]; then MODEL_NOW="$(assistant_model)"; fi
if [ "$healthy" -eq 1 ] && [ -n "${ONTOS_ASSISTANT_WORKSPACE:-}" ] && [ -z "${DATADEX_SEED_LLM_API_KEY:-}" ]; then
  case "$MODEL_NOW" in
    none) NO_MODEL=1 ;;
    "") [ "$UPDATE" -eq 1 ] || NO_MODEL=1 ;;
  esac
fi
NO_MODEL_LINE="No model yet: after signing in, choose one in Settings › Assistant (the chat waits until you do)."
cat <<EOF

  ✅ Terazu ${said}
     Console   : ${LINK_BASE}/operator
     Health    : ${url}
     Agent     : bundled secure-agent (Oracle + SQL Server drivers baked in)
EOF
# After a first install (whose trial paragraph came above), an update or a start says the license in one short line, as
# --status does: the trial's days left, never its whole paragraph again (the second first-hour walk, 6 Dec 2026).
if [ "$healthy" -eq 1 ] && [ "$UPDATE" -eq 1 ]; then
  printf '     License   : %s\n' "$(license_words "$(license_json)")"
fi
# The assistant's line, as --status prints it; left out where the no-model line below says it.
if [ "$healthy" -eq 1 ] && [ "$NO_MODEL" -eq 0 ]; then
  printf '     Assistant : %s\n' "$(assistant_words "$MODEL_NOW")"
fi
if [ -n "$SETUP_LINK" ]; then
  cat <<EOF

  First owner: open this link to make your account. It works once, for 24 hours, and the
  account it makes owns every workspace here:
     ${SETUP_LINK}
EOF
  [ -z "$SETUP_LOCAL" ] || printf '     On this machine: %s\n' "$SETUP_LOCAL"
  # The address is this host's own name only when nothing better was known: one sentence, then.
  [ "$LINK_ASSUMED" -eq 0 ] || printf "  If the link doesn't open, put your address for this host in place of %s (or set DATADEX_PUBLIC_URL in .env, then ./install.sh --update).\n" "$LINK_BASE"
  [ "$NO_MODEL" -eq 0 ] || printf '  %s\n' "$NO_MODEL_LINE"
  printf '  A new link, if this one is lost or runs out: ./install.sh --setup-link\n'
elif [ "$NO_MODEL" -eq 1 ]; then
  printf '\n  %s\n' "$NO_MODEL_LINE"
fi
# The sample company is offered, never loaded: only while this install has no connection yet (or that can't be told).
# >>> sample-offer (scripts/sample_company_smoke_test.py runs this block)
connection_count() { # shellcheck disable=SC2086
  $COMPOSE $FILES exec -T postgres sh -c 'psql -X -q -At -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT COUNT(*) FROM connections"' 2>/dev/null | tr -d ' \r\n' || true
}
if [ "$healthy" -eq 1 ] && case "$(connection_count)" in ""|0) true ;; *) false ;; esac; then
  cat <<EOF

  Try it on a made-up company first: ./install.sh --sample loads Meridian Retail, invented data to ask the assistant about.
EOF
fi
# <<< sample-offer
# The data-removal steps are in the README with their warning, never here: one paste would wipe every byte.
cat <<EOF

  Manage:
     ./install.sh --status      # address, health, version, license, the assistant's model, containers
     ./install.sh --logs control-plane
     ./install.sh --stop        # stop (keeps data)
     ./install.sh --start       # start again; downloads nothing
     ./install.sh --update      # after dropping in a newer bundle / pulling new source

EOF
# <<< summary
