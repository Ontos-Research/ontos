#!/usr/bin/env bash
# Terazu self-hosted installer — one command to a running control plane + agent.
#
# Three ways to run:
#   * From the repo (online): builds the images from source.
#   * From an offline bundle (air-gapped): loads pre-built images (see build-bundle.sh).
#   * From a registry (GHCR): pulls prebuilt images (needs ONTOS_REGISTRY in .env).
# The mode is auto-detected; override with --offline / --build / --registry.
#
# Usage:  ./install.sh [--update] [--offline|--build|--registry] [--skip-preflight] [--no-build]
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
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

log()  { printf '\033[1;36m[ontos]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[ontos]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ontos]\033[0m %s\n' "$*" >&2; exit 1; }

MODE=""; UPDATE=0; SKIP_PREFLIGHT=0; BUILD_FLAG="--build"; FORCE_RECREATE=""
TASK=""; RESTORE_FILE=""; BACKUP_DIR=""; ASSUME_YES=0; SUPPORT_NAMES=""; LOG_SERVICE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --offline)  MODE=offline ;;
    --build)    MODE=build ;;
    --registry) MODE=registry ;;
    --update)  UPDATE=1; FORCE_RECREATE="--force-recreate" ;;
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
    -h|--help) sed -n '2,24p' "$SCRIPT_DIR/$(basename "$0")" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
  shift
done
if [ -n "$TASK" ] && [ ! -f "$SCRIPT_DIR/.env" ]; then
  die "--$TASK works on an installed Terazu, and there is no .env here: run ./install.sh first."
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

# --- 2. Resolve mode (offline vs build) ------------------------------------
if [ -z "$MODE" ]; then
  if [ -f .env ] && grep -q '^ONTOS_REGISTRY=.' .env; then MODE=registry
  elif [ -f images.tar.gz ]; then MODE=offline
  elif [ -f docker-compose.build.yml ]; then MODE=build
  else die "Cannot determine mode: set ONTOS_REGISTRY in .env (registry), or provide images.tar.gz (offline) / docker-compose.build.yml (build)."
  fi
fi
case "$MODE" in
  offline|registry) FILES="-f docker-compose.yml"; BUILD_FLAG="" ;;
  build) FILES="-f docker-compose.yml -f docker-compose.build.yml" ;;
esac
log "Engine: ${COMPOSE} · mode: ${MODE}$([ "$UPDATE" -eq 1 ] && echo ' · update')"

rand() { openssl rand -hex "${1:-16}" 2>/dev/null || python3 -c "import secrets,sys;print(secrets.token_hex(int(sys.argv[1])))" "${1:-16}"; }
ask() { # ask <var> <prompt> <default>
  local __var=$1 __prompt=$2 __default=${3:-} __reply=""
  if [ -t 0 ]; then
    read -r -p "$(printf '\033[1;36m? \033[0m%s%s: ' "$__prompt" "${__default:+ [$__default]}")" __reply || true
  fi
  printf -v "$__var" '%s' "${__reply:-$__default}"
}

# --- 3. Configure .env -----------------------------------------------------
DATADEX_PORT="${DATADEX_PORT:-8080}"
if [ "$UPDATE" -eq 1 ]; then
  [ -f .env ] || die "--update needs an existing .env — run ./install.sh first."
  set -a; . ./.env; set +a
  log "Reusing existing .env (data volume preserved)."
elif [ -f .env ]; then
  log ".env exists — reusing it (delete it to reconfigure)."
  set -a; . ./.env; set +a
else
  log "First run — configuring .env"
  POSTGRES_PASSWORD="$(rand 16)"
  DATADEX_SECRETS_KEY="$(rand 32)"
  DATADEX_GATEWAY_TOKEN="$(rand 32)"
  ask DATADEX_SEED_LLM_PROVIDER "LLM provider (openai/groq)" "openai"
  ask DATADEX_SEED_LLM_API_KEY  "LLM API key (blank to configure later in the console)" ""
  case "$DATADEX_SEED_LLM_PROVIDER" in
    groq) default_model="openai/gpt-oss-120b" ;;
    *)    default_model="gpt-5.4-mini" ;;
  esac
  ask DATADEX_SEED_LLM_MODEL "LLM model" "$default_model"
  ask BASE_URL "OpenAI-compatible base URL (blank = public API)" ""
  DATADEX_OPENAI_RESPONSES_URL=""; DATADEX_GROQ_URL=""
  if [ -n "$BASE_URL" ]; then
    case "$DATADEX_SEED_LLM_PROVIDER" in
      groq) DATADEX_GROQ_URL="$BASE_URL" ;;
      *)    DATADEX_OPENAI_RESPONSES_URL="$BASE_URL" ;;
    esac
  fi
  ask ONTOS_LICENSE "License key from Ontos Research (paste it; blank if it is in ./license.key)" ""
  # Settings › Feedback's "Send to Terazu" writes an email to this address; there is no default.
  ask ONTOS_SUPPORT_EMAIL "Support address that people's feedback is emailed to (blank to set later in .env)" ""
  ONTOS_REGISTRY="${ONTOS_REGISTRY:-}"; ONTOS_VERSION="${ONTOS_VERSION:-local}"
  if [ "$MODE" = registry ]; then
    ask _OWNER "GHCR owner (your GitHub username or org)" ""
    [ -n "$_OWNER" ] && ONTOS_REGISTRY="ghcr.io/${_OWNER}/"
    ask ONTOS_VERSION "Image version to pull" "latest"
  fi
  cat > .env <<EOF
POSTGRES_PASSWORD=$POSTGRES_PASSWORD
DATADEX_SECRETS_KEY=$DATADEX_SECRETS_KEY
DATADEX_GATEWAY_TOKEN=$DATADEX_GATEWAY_TOKEN
DATADEX_PORT=$DATADEX_PORT
DATADEX_AGENT_MAX_RUNS=${DATADEX_AGENT_MAX_RUNS:-4}
DATADEX_SEED_LLM_PROVIDER=$DATADEX_SEED_LLM_PROVIDER
DATADEX_SEED_LLM_API_KEY=$DATADEX_SEED_LLM_API_KEY
DATADEX_SEED_LLM_MODEL=$DATADEX_SEED_LLM_MODEL
DATADEX_OPENAI_RESPONSES_URL=$DATADEX_OPENAI_RESPONSES_URL
DATADEX_GROQ_URL=$DATADEX_GROQ_URL
ONTOS_LICENSE=$ONTOS_LICENSE
ONTOS_SUPPORT_EMAIL=$ONTOS_SUPPORT_EMAIL
ONTOS_REGISTRY=$ONTOS_REGISTRY
ONTOS_VERSION=$ONTOS_VERSION
DATADEX_AUDIT_RETENTION_DAYS=400
EOF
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
    _n=16; [ "$_v" != POSTGRES_PASSWORD ] && _n=32
    _val="$(rand $_n)"; printf -v "$_v" '%s' "$_val"
    if [ -f .env ] && grep -q "^$_v=" .env; then
      python3 - "$_v" "$_val" <<'PY'
import re, sys
v, val = sys.argv[1], sys.argv[2]
s = open('.env').read()
open('.env', 'w').write(re.sub(rf'^{v}=.*$', f'{v}={val}', s, flags=re.M))
PY
    else
      printf '%s=%s\n' "$_v" "$_val" >> .env
    fi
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
if [ -n "${ONTOS_ASSISTANT_WORKSPACE:-}" ]; then
  FILES="$FILES -f docker-compose.assistant.yml"
  if [ -f google_service_account.json ]; then
    FILES="$FILES -f docker-compose.assistant-vertex.yml"
  fi
  log "Terazu assistant on for workspace '${ONTOS_ASSISTANT_WORKSPACE}' (its log: ./install.sh --logs assistant)."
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
  fi
  export DATADEX_BIND
  HTTPS_ON=1
  log "HTTPS on — the proxy serves ./tls/tls.crt on port ${DATADEX_HTTPS_PORT:-443}; plain HTTP answers on ${DATADEX_BIND} only."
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

# --- 3f. License: the control plane refuses to start without one -----------
# A key in ./license.key (as Ontos Research sends it) goes into .env, so updates keep it.
if [ -z "${ONTOS_LICENSE:-}" ] && [ -f license.key ]; then
  ONTOS_LICENSE="$(tr -d ' \r\n' < license.key)"
  if grep -q '^ONTOS_LICENSE=' .env; then
    python3 - "$ONTOS_LICENSE" <<'PY'
import re, sys
s = open('.env').read()
open('.env', 'w').write(re.sub(r'^ONTOS_LICENSE=.*$', 'ONTOS_LICENSE=' + sys.argv[1], s, flags=re.M))
PY
  else
    printf 'ONTOS_LICENSE=%s\n' "$ONTOS_LICENSE" >> .env
  fi
  log "License read from ./license.key into .env."
fi
[ -n "${ONTOS_LICENSE:-}" ] || die "No license: the control plane will not start without one. Put it in .env as ONTOS_LICENSE=<key>, or in ./license.key next to this script, then run ./install.sh again."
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
wait_healthy() {
  local url="http://127.0.0.1:${DATADEX_PORT:-8080}/health"
  for _ in $(seq 1 60); do
    if curl -sf -m 3 --noproxy '127.0.0.1,localhost' "$url" >/dev/null 2>&1; then return 0; fi
    sleep 3
  done
  return 1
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
if [ "$SKIP_PREFLIGHT" -eq 0 ] && [ -n "${DATADEX_SEED_LLM_API_KEY:-}" ]; then
  if [ -n "${DATADEX_OPENAI_RESPONSES_URL:-}${DATADEX_GROQ_URL:-}" ]; then
    probe="${DATADEX_OPENAI_RESPONSES_URL:-$DATADEX_GROQ_URL}"
  elif [ "${DATADEX_SEED_LLM_PROVIDER:-openai}" = "groq" ]; then
    probe="https://api.groq.com/openai/v1/models"
  else
    probe="https://api.openai.com/v1/models"
  fi
  log "Preflight: probing LLM endpoint…"
  code="$(curl -sS -o /dev/null -m 8 -w '%{http_code}' -H "Authorization: Bearer ${DATADEX_SEED_LLM_API_KEY}" "$probe" 2>/dev/null || echo 000)"
  if [ "$code" = "000" ]; then
    warn "LLM endpoint NOT reachable from this host ($probe)."
    warn "If egress is blocked, set DATADEX_OPENAI_RESPONSES_URL / DATADEX_GROQ_URL to an in-network endpoint in .env."
    warn "Continuing anyway (re-run with --skip-preflight to silence)."
  else
    log "LLM endpoint reachable (HTTP $code)."
  fi
fi

# --- 5. Offline: load images ------------------------------------------------
if [ "$MODE" = offline ]; then
  [ -f images.tar.gz ] || die "offline mode but images.tar.gz not found next to this script."
  log "Loading pre-built images ($ENGINE load)…"
  $ENGINE load -i images.tar.gz >/dev/null
fi

# --- 5b. Registry: pull images ----------------------------------------------
if [ "$MODE" = registry ]; then
  [ -n "${ONTOS_REGISTRY:-}" ] || die "registry mode needs ONTOS_REGISTRY in .env (e.g. ghcr.io/<owner>/)."
  log "Pulling images from ${ONTOS_REGISTRY}…"
  # shellcheck disable=SC2086
  $COMPOSE $FILES pull || die "Pull failed. If the packages are private: $ENGINE login ghcr.io -u <user>"
fi

# --- 5c. Build mode: build the images now, so the step below can run them ----
if [ "$MODE" = build ] && [ -n "$BUILD_FLAG" ]; then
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
if [ "$UPDATE" -eq 1 ]; then
  # shellcheck disable=SC2086
  $COMPOSE $FILES run --rm --no-deps --user 0 --entrypoint chown control-plane -R 10001:10001 /shared >/dev/null \
    || warn "Couldn't set the shared seed volume's owner to uid 10001; if the agent can't read its token, run: $COMPOSE $FILES run --rm --no-deps --user 0 --entrypoint chown control-plane -R 10001:10001 /shared"
fi

# --- 6. Start ----------------------------------------------------------------
log "Starting the stack…"
# shellcheck disable=SC2086
$COMPOSE $FILES up -d $FORCE_RECREATE

# --- 7. Wait for health -----------------------------------------------------
url="http://127.0.0.1:${DATADEX_PORT:-8080}/health"
log "Waiting for the control plane at ${url} …"
healthy=0
for _ in $(seq 1 60); do
  if curl -sf -m 3 --noproxy '127.0.0.1,localhost' "$url" >/dev/null 2>&1; then healthy=1; break; fi
  sleep 3
done
[ "$healthy" -eq 1 ] && log "Control plane healthy." || warn "Control plane not healthy yet. Inspect: $COMPOSE $FILES logs control-plane"

# --- 7b. The first owner's setup link (ROADMAP ruling 61) --------------------
# Sign-in is on from the first start; until someone has an account, the console makes one only
# from this one-time link. Once an account exists the command says so and prints nothing.
# The link's address: DATADEX_PUBLIC_URL, else the HTTPS address while HTTPS is on (plain HTTP then
# answers on this host only), else this host's plain HTTP port.
setup_link_base() {
  if [ -n "${DATADEX_PUBLIC_URL:-}" ]; then
    echo "$DATADEX_PUBLIC_URL"
  elif [ "$HTTPS_ON" -eq 1 ]; then
    local port="${DATADEX_HTTPS_PORT:-443}"
    echo "https://${ONTOS_HTTPS_HOST:-$(hostname -f 2>/dev/null || hostname)}$([ "$port" = 443 ] || echo ":$port")"
  else
    echo "http://$(hostname -f 2>/dev/null || hostname):${DATADEX_PORT:-8080}"
  fi
}
SETUP_LINK=""
if [ "$healthy" -eq 1 ]; then
  # shellcheck disable=SC2086
  SETUP_LINK="$($COMPOSE $FILES exec -T control-plane python3 apps/api/main.py setup-link --base-url "$(setup_link_base)" 2>/dev/null | tail -n 1 || true)"
fi

# --- 7c. Can the agent get out? (founder, 8 Nov 2026: fail loudly on proxy issues) -------------------
# One request from the secure agent's own container to Google's sign-in and the BigQuery API (the cloud source it
# reads) and to the model's host, through HTTPS_PROXY when it is set — the same settings its reads use. Printed,
# never fatal: a host the agent can't reach is said here, with the .env lines that fix it, instead of as a
# discovery that never ends. The agent checks again each time it starts, and the console's agent card says so.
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
egress_check() {
  local args=(--host oauth2.googleapis.com --host bigquery.googleapis.com) model out proxy_host
  model="$(egress_model_url)"
  [ -n "$model" ] && args+=(--url "$model")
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
verb=$([ "$UPDATE" -eq 1 ] && echo "updated" || echo "up")
cat <<EOF

  ✅ Terazu is ${verb}.
     Console : $([ "$HTTPS_ON" -eq 1 ] && echo "https://<this-host>:${DATADEX_HTTPS_PORT:-443}/operator" || echo "http://<this-host>:${DATADEX_PORT:-8080}/operator")
     Health  : ${url}
     Agent   : bundled secure-agent (Oracle + SQL Server drivers baked in)
EOF
if [ -n "$SETUP_LINK" ]; then
  cat <<EOF

  First owner: open this link to make your account. It works once, for 24 hours, and the
  account it makes owns every workspace here:
     ${SETUP_LINK}
  Another one: $COMPOSE $FILES exec control-plane python3 apps/api/main.py setup-link
EOF
fi
cat <<EOF

  Manage:
     $COMPOSE $FILES ps
     $COMPOSE $FILES logs -f control-plane
     ./install.sh --update      # after dropping in a newer bundle / pulling new source
     $COMPOSE $FILES down       # stop (keeps data)
     $COMPOSE $FILES down -v    # stop and wipe all data

EOF
