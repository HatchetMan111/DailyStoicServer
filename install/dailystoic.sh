#!/usr/bin/env bash
# =============================================================================
#  🏛️  Daily Stoic – Proxmox VE One-Liner Installer (Community-Scripts-Stil)
#  Repo:   https://github.com/HatchetMan111/DailyStoicServer
#  App:    https://github.com/ddiazag1/daily-stoic (366-Tage-Stoa-Lesebuch, PWA)
#
#  Erstellt einen unprivilegierten LXC-Container (Debian 13, Fallback 12) und
#  serviert darin die statische PWA „Daily Stoic“ über nginx. Diese Ausgabe
#  ist vollständig deutsch (UI + alle 366 Tage: Zitate, Titel, Reflexionen,
#  praktische Übungen); die englische Originalfassung bleibt über den
#  EN/DE-Umschalter in der Kopfzeile erreichbar. Kein Backend, keine Datenbank,
#  keine Cloud – Notizen und gemerkte Tage bleiben im Browser (localStorage).
#
#  Architektur im Container: nginx (Port 8785) liefert /opt/daily-stoic/site
#  aus (index.html, app.js, i18n.js, styles.css, fonts/, icons/,
#  data/entries.{de,en}.json, manifest.webmanifest, sw.js) und beantwortet
#  GET /health mit 200 "ok". Der Installer lädt das Site-Verzeichnis aus
#  diesem Repo; Updates tauschen es atomar aus.
#
#  Installation (auf dem Proxmox-Host als root):
#    bash -c "$(wget --no-cache --no-cookies -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)"
#
#  Mit Optionen (direkt hinter dem schließenden Anführungszeichen oder mit --):
#    ... " --id 150 --port 8785 --memory 512
#
#  Update / Status / Deinstall / Debug / Neu aufsetzen:
#    ... " --update   |  ... " --status  |  ... " --uninstall --yes  |  ... " --debug
#    ... " --force     (eigenen Container löschen und frisch installieren; mit --yes ohne Rückfrage)
# =============================================================================

# shellcheck disable=SC1111  # deutsche Anführungszeichen („…“) sind Absicht
set -Eeuo pipefail

# ── Identität & Defaults ────────────────────────────────────────────────────
INSTALLER_VERSION="1.1.0"
APP_DISPLAY="Daily Stoic"
CT_HOSTNAME="${CT_HOSTNAME:-daily-stoic}"
SITE_DIR="/opt/daily-stoic/site"
APP_DIR="/opt/daily-stoic"
CONF_FILE="/etc/daily-stoic.conf"
SERVICE_NAME="nginx"
HEALTH_PATH="/health"
REPO_OWNER="HatchetMan111"
REPO_NAME="DailyStoicServer"
REPO_REF="main"
TARBALL_URL="https://github.com/${REPO_OWNER}/${REPO_NAME}/archive/refs/heads/${REPO_REF}.tar.gz"
RAW_URL="https://raw.githubusercontent.com/${REPO_OWNER}/${REPO_NAME}/main/install/dailystoic.sh"
UPSTREAM_URL="https://github.com/ddiazag1/daily-stoic"
# shellcheck disable=SC2016  # Absicht: Literal für Ausgaben/README
ONE_LINER="bash -c \"\$(wget --no-cache --no-cookies -qLO - ${RAW_URL})\""

DEFAULT_PORT=8785
DEFAULT_CORES=1
DEFAULT_RAM=1024           # MB – nginx + statische Dateien (Skill-Default 1–2 GB)
DEFAULT_SWAP=512
DEFAULT_DISK=4             # GB – Debian + nginx + Site (~15 MB belegt)
DEFAULT_BRIDGE="vmbr0"
DEFAULT_TZ="Europe/Berlin"

# ── Zustand (per Umgebungsvariable überschreibbar) ──────────────────────────
CT_ID="${CT_ID:-${CTID:-}}"

PORT_EXPLICIT=0
if [[ -n "${PORT:-}" || -n "${HOST_PORT:-}" ]]; then PORT_EXPLICIT=1; fi
PORT="${PORT:-${HOST_PORT:-$DEFAULT_PORT}}"
CORES="${CORES:-${CPU:-$DEFAULT_CORES}}"
RAM="${RAM:-${MEMORY:-$DEFAULT_RAM}}"
SWAP="${SWAP:-$DEFAULT_SWAP}"
DISK="${DISK:-${ROOTFS:-$DEFAULT_DISK}}"
STORAGE="${STORAGE:-}"
BRIDGE="${BRIDGE:-$DEFAULT_BRIDGE}"
UNPRIV="${UNPRIV:-${UNPRIVILEGED:-1}}"
STATIC_IP="${STATIC_IP:-}"
GATEWAY="${GATEWAY:-}"
CT_PASSWORD="${CT_PASSWORD:-}"
TZ_NAME="${TZ:-$DEFAULT_TZ}"
TEMPLATE_VOLID=""
CT_IP=""

MODE="install"
NON_INTERACTIVE=0
YES=0
DEBUG=0
FORCE_RECREATE=0
CURRENT_STAGE="Initialisierung"
LOG_FILE="${DAILYSTOIC_LOG_FILE:-/tmp/dailystoic-installer-$(date +%Y%m%d-%H%M%S).log}"

# ── Ausgabe ─────────────────────────────────────────────────────────────────
if [[ -t 1 ]]; then
  GN=$'\033[1;32m'; YW=$'\033[1;33m'; RD=$'\033[1;31m'; BL=$'\033[1;36m'; CL=$'\033[0m'
else
  GN=""; YW=""; RD=""; BL=""; CL=""
fi
msg_info() { printf '%s[INFO]%s %s\n' "$BL" "$CL" "$*"; }
msg_ok()   { printf '%s[ OK ]%s %s\n' "$GN" "$CL" "$*"; }
msg_warn() { printf '%s[WARN]%s %s\n' "$YW" "$CL" "$*" >&2; }
msg_err()  { printf '%s[FAIL]%s %s\n' "$RD" "$CL" "$*" >&2; }

# Komplettes Log mitschneiden (sofern beschreibbar). Passwortzeilen werden
# nur auf dem Terminal gezeigt und im Log redigiert.
if mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null && : >>"$LOG_FILE" 2>/dev/null; then
  exec > >(tee >(sed -u -E 's/^(  Root-PW   : ).*/\1(nicht protokolliert – nur Terminalausgabe)/' >> "$LOG_FILE")) 2>&1
fi

# ── Fehlerkette: Exit-Code, Zeile, Befehl, Phase, CTID + Container-Diagnose ──
on_error() {
  local rc=$1 line=$2 cmd=$3
  {
    printf '\n==================== FEHLER ====================\n'
    printf 'Exit-Code : %s\n' "$rc"
    printf 'Zeile     : %s\n' "$line"
    printf 'Befehl    : %s\n' "$cmd"
    printf 'Phase     : %s\n' "$CURRENT_STAGE"
    printf 'CTID      : %s\n' "${CT_ID:-<noch nicht gesetzt>}"
    printf 'Log       : %s\n' "$LOG_FILE"
    printf '================================================\n'
  } >&2
  if [[ -n "${CT_ID:-}" ]] && ct_exists "$CT_ID" && ct_running "$CT_ID"; then
    msg_err "--- systemctl status ${SERVICE_NAME} ---"
    pct exec "$CT_ID" -- systemctl status "$SERVICE_NAME" --no-pager -l 2>&1 | tail -n 20 >&2 || true
    msg_err "--- nginx -t ---"
    pct exec "$CT_ID" -- nginx -t 2>&1 >&2 || true
    msg_err "--- journalctl -u ${SERVICE_NAME} (letzte 40 Zeilen) ---"
    pct exec "$CT_ID" -- journalctl -u "$SERVICE_NAME" -n 40 --no-pager 2>&1 >&2 || true
    msg_err "Container ${CT_ID} bleibt zur Inspektion bestehen: pct enter ${CT_ID}"
  fi
  if [[ -s "$LOG_FILE" ]]; then
    msg_err "--- letzte Logzeilen (${LOG_FILE}) ---"
    tail -n 20 "$LOG_FILE" >&2 || true
  fi
  printf 'Für den vollständigen bash-Trace denselben Befehl mit --debug starten.\n' >&2
}
trap 'rc=$?; trap - ERR; on_error "$rc" "$LINENO" "$BASH_COMMAND"; exit "$rc"' ERR

usage() {
  cat <<EOF
${APP_DISPLAY}-Installer für Proxmox VE (Installer v${INSTALLER_VERSION})

  bash $0 [Optionen]

Optionen:
  --update                Vorhandene Installation aktualisieren (Site neu laden + nginx neu starten)
  --status                Status der Installation anzeigen
  --uninstall [--yes]     Container stoppen und löschen (Notizen im Browser bleiben unberührt)
  --force                 Eigenen Container löschen und frisch installieren (mit --yes ohne Rückfrage)
  --non-interactive       Keine Rückfragen; Defaults / Umgebungsvariablen verwenden
  --debug                 Bash-Trace (set -x) für die Fehlersuche
  -h, --help              Diese Hilfe

Installations-Optionen:
  --id <CTID>             Container-ID (Default: pvesh get /cluster/nextid)
  --hostname <name>       Container-Hostname (Default: ${CT_HOSTNAME})
  --ip <CIDR>             Statische IP, z. B. 10.120.1.50/24 (Default: DHCP)
  --gateway <IP>          Gateway für statische IP
  --port <n>              Web-Port (Default: ${DEFAULT_PORT}, Bereich 1024–65535)
  --cores <n>             vCPU-Kerne (Default: ${DEFAULT_CORES})
  --memory <MB>           RAM in MB (Default: ${DEFAULT_RAM})
  --swap <MB>             Swap in MB (Default: ${DEFAULT_SWAP})
  --disk <GB>             Root-Disk in GB (Default: ${DEFAULT_DISK})
  --storage <name>        Ziel-Storage (Default: automatisch, Thin-Pool mit Reserve zuerst)
  --bridge <name>         Netzwerk-Bridge (Default: ${DEFAULT_BRIDGE})
  --password <pw>         Root-Passwort im Container (Default: verdeckt abfragen bzw. generieren)

Umgebungsvariablen: CTID CPU CORES RAM MEMORY SWAP DISK ROOTFS STORAGE BRIDGE
                    STATIC_IP GATEWAY CT_PASSWORD PORT HOST_PORT TZ UNPRIV

Beispiele:
  ${ONE_LINER} -- --non-interactive --id 150
  ${ONE_LINER} -- --update --id 150
  ${ONE_LINER} -- --uninstall --id 150 --yes
EOF
}

# ── Argumente ───────────────────────────────────────────────────────────────
# Aufruf `bash -c "$(wget ...)" --update` liefert die Option als $0 (ohne `--`).
if [[ "${0:-}" == --* && "${0:-}" != "--" ]]; then
  set -- "$0" "$@"
fi

need_value() { # <option>
  (( $# >= 2 )) || { msg_err "Option $1 braucht einen Wert."; usage >&2; exit 1; }
}

while (($#)); do
  case "$1" in
    ""|"--"|'"'|"'")   ;;
    --update)          MODE="update" ;;
    --status)          MODE="status" ;;
    --uninstall)       MODE="uninstall" ;;
    --force)           FORCE_RECREATE=1 ;;
    --yes|-y)          YES=1 ;;
    --non-interactive) NON_INTERACTIVE=1 ;;
    --debug|-x)        DEBUG=1 ;;
    --id|--ctid)       need_value "$@"; CT_ID="$2"; shift ;;
    --hostname)        need_value "$@"; CT_HOSTNAME="$2"; shift ;;
    --ip|--static-ip)  need_value "$@"; STATIC_IP="$2"; shift ;;
    --gateway|--gw)    need_value "$@"; GATEWAY="$2"; shift ;;
    --port)            need_value "$@"; PORT="$2"; PORT_EXPLICIT=1; shift ;;
    --cores|--cpu)     need_value "$@"; CORES="$2"; shift ;;
    --memory|--ram)    need_value "$@"; RAM="$2"; shift ;;
    --swap)            need_value "$@"; SWAP="$2"; shift ;;
    --disk|--rootfs)   need_value "$@"; DISK="$2"; shift ;;
    --storage)         need_value "$@"; STORAGE="$2" ; shift ;;
    --bridge)          need_value "$@"; BRIDGE="$2"; shift ;;
    --password)        need_value "$@"; CT_PASSWORD="$2"; shift ;;
    -h|--help)         usage; exit 0 ;;
    *)                 msg_err "Unbekannte Option: $1"; usage >&2; exit 1 ;;
  esac
  shift
done

if (( DEBUG )); then set -x; fi

# ── Grundfunktionen ─────────────────────────────────────────────────────────
require_root() {
  [[ ${EUID:-$(id -u)} -eq 0 ]] || {
    msg_err "Bitte als root ausführen (Proxmox-Shell oder sudo -i)."
    exit 1
  }
  command -v pct >/dev/null 2>&1 || {
    msg_err "pct nicht gefunden – läuft das auf einem Proxmox-VE-Host?"
    exit 1
  }
}

ct_exists()  { pct status "$1" &>/dev/null; }
ct_running() { [[ "$(pct status "$1" 2>/dev/null || true)" == *running* ]]; }

ct_hostname() {
  pct config "$1" 2>/dev/null | awk -F': ' '/^hostname:/{print $2; exit}' || true
}

find_ct_by_hostname() {
  local id name
  while read -r id _; do
    [[ -n "$id" ]] || continue
    name=$(ct_hostname "$id")
    if [[ "$name" == "$CT_HOSTNAME" ]]; then
      printf '%s\n' "$id"
      return 0
    fi
  done < <(pct list 2>/dev/null | awk 'NR>1 {print $1}')
  return 1
}

next_free_id() {
  local id
  id=$(pvesh get /cluster/nextid 2>/dev/null | tr -d '"\r\n ' || true)
  [[ "$id" =~ ^[0-9]+$ ]] || id=100
  if (( 10#$id < 100 )); then id=100; fi
  while pct status "$id" &>/dev/null || qm status "$id" &>/dev/null; do
    id=$((id + 1))
  done
  printf '%s\n' "$id"
}

get_ct_ip() { # <ctid> – wartet bis zu 60 s auf eine IPv4-Adresse
  local id=$1 i ip
  for (( i = 1; i <= 60; i++ )); do
    ip=$(pct exec "$id" -- ip -4 -o addr show dev eth0 2>/dev/null \
      | awk '{print $4}' | cut -d/ -f1 | head -n1 || true)
    if [[ -n "$ip" ]]; then printf '%s\n' "$ip"; return 0; fi
    sleep 1
  done
  return 1
}

wait_for_container() {
  CURRENT_STAGE="Container-Start"
  local i
  for (( i = 1; i <= 60; i++ )); do
    if ct_running "$CT_ID"; then break; fi
    sleep 1
  done
  if ! ct_running "$CT_ID"; then
    msg_err "Container ${CT_ID} läuft nach 60 s nicht."
    pct status "$CT_ID" || true
    exit 1
  fi

  CT_IP=$(get_ct_ip "$CT_ID" || true)
  [[ -n "$CT_IP" ]] || {
    msg_err "Container ${CT_ID} hat keine IPv4-Adresse erhalten."
    pct exec "$CT_ID" -- ip addr || true
    exit 1
  }
  msg_ok "Container-IP: ${CT_IP}"
}

# Führt ein Skript (von stdin) im Container aus; Argumente werden als $1…$n
# übergeben – vermeidet Quoting-Fallen in langen In-Container-Skripten.
ct_run() {
  local script
  script=$(cat)
  pct exec "$CT_ID" -- bash -c "$script" -- "$@" < /dev/null
}

ask() { # <prompt> <default> <zielvariable>
  local prompt=$1 default=$2 __var=$3 answer=""
  if (( NON_INTERACTIVE )); then
    printf -v "$__var" '%s' "$default"
    return
  fi
  if [[ -n "$default" ]]; then
    read -erp "${prompt} [${default}]: " answer || true
  else
    read -erp "${prompt}: " answer || true
  fi
  printf -v "$__var" '%s' "${answer:-$default}"
}

ask_password() { # <prompt> <zielvariable> – verdeckt, leer = generieren, min. 12 Zeichen
  local prompt=$1 __var=$2 p1="" p2=""
  if (( NON_INTERACTIVE )); then
    printf -v "$__var" '%s' "$CT_PASSWORD"
    return 0
  fi
  if [[ -n "$CT_PASSWORD" ]]; then
    printf -v "$__var" '%s' "$CT_PASSWORD"
    return 0
  fi
  while true; do
    read -rsp "${prompt} (leer = automatisch generieren): " p1; echo
    if [[ -z "$p1" ]]; then
      printf -v "$__var" ''
      return 0
    fi
    if (( ${#p1} < 12 )); then
      msg_warn "Mindestens 12 Zeichen."
      continue
    fi
    read -rsp "Passwort wiederholen: " p2; echo
    if [[ "$p1" == "$p2" ]]; then
      printf -v "$__var" '%s' "$p1"
      return 0
    fi
    msg_warn "Passwörter stimmen nicht überein."
  done
}

ask_yes_no() { # <prompt> <default: y|n>
  local prompt=$1 default=${2:-n} answer=""
  if (( NON_INTERACTIVE )); then
    [[ "$default" == "y" ]]
    return
  fi
  read -r -p "${prompt} [j/N]: " answer || true
  answer=${answer:-$default}
  [[ "$answer" =~ ^[jJyY]$ ]]
}

# ── Validierung ─────────────────────────────────────────────────────────────
validate_ctid_format() {
  local id="${1:-}"
  if ! [[ "$id" =~ ^[0-9]+$ ]] || (( 10#$id < 100 || 10#$id > 999999999 )); then
    msg_err "Ungültige Container-ID: '${id}' (numerisch, Bereich 100–999999999)."
    return 1
  fi
  return 0
}

validate_ctid_free() {
  local id="${1:-}"
  validate_ctid_format "$id" || return 1
  if pct status "$id" &>/dev/null || qm status "$id" &>/dev/null; then
    msg_err "Container-ID ${id} ist bereits belegt (CT oder VM)."
    return 1
  fi
  return 0
}

validate_inputs() {
  if [[ -n "$CT_ID" ]]; then validate_ctid_format "$CT_ID" || exit 1; fi

  if ! [[ "$PORT" =~ ^[0-9]+$ ]] || (( 10#$PORT < 1024 || 10#$PORT > 65535 )); then
    msg_err "Ungültiger Port: '${PORT}' (erlaubt 1024–65535 – nginx läuft als Nicht-root)."
    exit 1
  fi
  if ! [[ "$CORES" =~ ^[0-9]+$ ]] || (( 10#$CORES < 1 || 10#$CORES > 64 )); then
    msg_err "Ungültige CPU-Anzahl: '${CORES}' (1–64)."
    exit 1
  fi
  if ! [[ "$RAM" =~ ^[0-9]+$ ]] || (( 10#$RAM < 256 || 10#$RAM > 131072 )); then
    msg_err "Ungültige RAM-Größe: '${RAM}' MB (256–131072)."
    exit 1
  fi
  if ! [[ "$SWAP" =~ ^[0-9]+$ ]] || (( 10#$SWAP > 65536 )); then
    msg_err "Ungültige Swap-Größe: '${SWAP}' MB (0–65536)."
    exit 1
  fi
  if ! [[ "$DISK" =~ ^[0-9]+$ ]] || (( 10#$DISK < 2 || 10#$DISK > 1024 )); then
    msg_err "Ungültige Disk-Größe: '${DISK}' GB (2–1024)."
    exit 1
  fi
  if ! [[ "$CT_HOSTNAME" =~ ^[a-z][a-z0-9-]{0,62}$ ]]; then
    msg_err "Ungültiger Hostname: '${CT_HOSTNAME}' (klein, a–z/0–9/-, max. 63 Zeichen)."
    exit 1
  fi
  if ! [[ "$BRIDGE" =~ ^[A-Za-z0-9._-]+$ ]]; then
    msg_err "Ungültige Bridge: '${BRIDGE}'."
    exit 1
  fi
  if [[ -n "$STORAGE" ]] && ! [[ "$STORAGE" =~ ^[A-Za-z0-9._-]+$ ]]; then
    msg_err "Ungültiger Storage-Name: '${STORAGE}'."
    exit 1
  fi
  if [[ -n "$STATIC_IP" ]]; then
    if ! [[ "$STATIC_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/([0-9]|[12][0-9]|3[0-2])$ ]]; then
      msg_err "Ungültige statische IP: '${STATIC_IP}' (CIDR erwartet, z. B. 10.120.1.50/24)."
      exit 1
    fi
    if [[ -n "$GATEWAY" ]] && ! [[ "$GATEWAY" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
      msg_err "Ungültiges Gateway: '${GATEWAY}'."
      exit 1
    fi
  elif [[ -n "$GATEWAY" ]]; then
    msg_warn "Gateway '${GATEWAY}' ohne --ip angegeben – wird ignoriert (DHCP)."
  fi
  if ! [[ "$UNPRIV" == "0" || "$UNPRIV" == "1" ]]; then
    msg_err "UNPRIV muss 0 oder 1 sein (Default 1 = unprivileged)."
    exit 1
  fi
  if ! [[ "$TZ_NAME" =~ ^[A-Za-z0-9_+/-]+$ ]]; then
    msg_err "Ungültige Zeitzone: '${TZ_NAME}'."
    exit 1
  fi
}

# ── Storage: Thin-Pools zuerst, aber nur mit Reserve ────────────────────────
select_storage() {
  CURRENT_STAGE="Storage-Auswahl"
  if [[ -n "$STORAGE" ]]; then
    if ! pvesm status --content rootdir 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx "$STORAGE"; then
      msg_err "Storage '${STORAGE}' existiert nicht oder unterstützt kein rootdir."
      pvesm status --content rootdir || true
      exit 1
    fi
    msg_warn "Storage '${STORAGE}' explizit vorgegeben – Platz/Reserve selbst geprüft?"
    return
  fi

  # pvesm status: Name Type Status Total Used Available % – PVE 9 in KiB (Header
  # enthält „KiB"), ältere Versionen in Bytes; der Header verrät die Einheit.
  local -a rows=()
  mapfile -t rows < <(pvesm status --content rootdir 2>/dev/null | LC_ALL=C awk '
    NR==1 { kib = ($0 ~ /KiB/) ? 1 : 0; next }
    $3 != "active" { next }
    {
      total = $4
      avail = $(NF-1)
      div = kib ? 1048576 : 1073741824
      printf "%s %s %.1f %.1f\n", $1, $2, total / div, avail / div
    }')

  local thin_pick="" thin_pick_avail="" other_pick="" other_pick_avail=""
  local row name type total_gb avail_gb reserve_gb fits
  for row in "${rows[@]}"; do
    read -r name type total_gb avail_gb <<< "$row"
    case "$type" in
      lvmthin|zfspool|btrfs)
        # Thin-Pool nur wählen, wenn nach der Disk mind. 25 % (min. 5 GB) frei bleiben.
        reserve_gb=$(LC_ALL=C awk -v t="$total_gb" 'BEGIN { r = t + 0; r = r * 0.25; if (r < 5) r = 5; printf "%.1f", r }')
        fits=$(LC_ALL=C awk -v a="$avail_gb" -v d="$DISK" -v r="$reserve_gb" \
          'BEGIN { a += 0; d += 0; r += 0; print (a - d >= r) ? "1" : "0" }')
        if (( fits )) && [[ -z "$thin_pick" ]]; then
          thin_pick="$name"; thin_pick_avail="$avail_gb"
        fi
        ;;
      dir|lvm)
        fits=$(LC_ALL=C awk -v a="$avail_gb" -v d="$DISK" 'BEGIN { a += 0; d += 0; print (a >= d) ? "1" : "0" }')
        if (( fits )) && [[ -z "$other_pick" ]]; then
          other_pick="$name"; other_pick_avail="$avail_gb"
        fi
        ;;
    esac
  done

  if [[ -n "$thin_pick" ]]; then
    STORAGE="$thin_pick"
    msg_info "Storage automatisch gewählt: ${STORAGE} (Thin-Pool, ${thin_pick_avail} GB frei)"
  elif [[ -n "$other_pick" ]]; then
    STORAGE="$other_pick"
    msg_info "Storage automatisch gewählt: ${STORAGE} (${other_pick_avail} GB frei)"
    msg_info "Hinweis: Thin-Pool hatte nicht genug Platz/Reserve – daher ${STORAGE}."
  else
    msg_err "Kein Storage hat genug freien Platz für ${DISK} GB (Thin-Pool zusätzlich mit 25 %/min. 5 GB Reserve)."
    pvesm status --content rootdir || true
    msg_info "pvesm status prüfen, aufräumen, kleineres --disk wählen oder STORAGE explizit setzen."
    exit 1
  fi
}

# ── Template ────────────────────────────────────────────────────────────────
select_template() {
  CURRENT_STAGE="Template"
  msg_info "Aktualisiere Template-Liste (pveam update)"
  pveam update >/dev/null 2>&1 || msg_warn "pveam update fehlgeschlagen – nutze vorhandene Template-Liste."

  local arch ver tpl="" avail
  arch=$(dpkg --print-architecture 2>/dev/null || echo amd64)
  avail=$(pveam available --section system 2>/dev/null || true)
  for ver in 13 12; do
    tpl=$(printf '%s\n' "$avail" | awk -v p="^debian-${ver}-standard_.*_${arch}\\.tar\\.zst$" '$2 ~ p {print $2}' | sort -V | tail -n1)
    [[ -n "$tpl" ]] && break
  done
  [[ -n "$tpl" ]] || {
    msg_err "Kein Debian-Template (13 oder 12, ${arch}) verfügbar (pveam available --section system)."
    exit 1
  }

  local -a tmpl_storages=()
  mapfile -t tmpl_storages < <(pvesm status --content vztmpl 2>/dev/null | awk 'NR>1 && $3=="active" {print $1}')
  (( ${#tmpl_storages[@]} > 0 )) || {
    msg_err "Kein Storage mit Content 'vztmpl' gefunden – Container-Template kann nicht geladen werden."
    exit 1
  }

  # Vorhandenes Template in irgendeinem vztmpl-Storage suchen (nichts doppelt laden).
  local st volid
  for st in "${tmpl_storages[@]}"; do
    volid=$(pveam list "$st" 2>/dev/null | awk '{print $1}' | grep -F "/$tpl" | head -n1 || true)
    if [[ -n "$volid" ]]; then
      TEMPLATE_VOLID="$volid"
      msg_ok "Template vorhanden: ${TEMPLATE_VOLID}"
      return
    fi
  done

  # Download-Storage: bevorzugt 'local', sonst der erste aktive vztmpl-Storage.
  local dl_storage=""
  for st in "${tmpl_storages[@]}"; do
    if [[ "$st" == "local" ]]; then dl_storage="$st"; fi
  done
  [[ -n "$dl_storage" ]] || dl_storage="${tmpl_storages[0]}"

  msg_info "Lade Template ${tpl} nach ${dl_storage}"
  pveam download "$dl_storage" "$tpl" >/dev/null 2>&1 || true

  volid=$(pveam list "$dl_storage" 2>/dev/null | awk '{print $1}' | grep -F "/$tpl" | head -n1 || true)
  [[ -n "$volid" ]] || {
    msg_err "Template ${tpl} wurde nicht in ${dl_storage} gefunden (pveam download fehlgeschlagen?)."
    exit 1
  }
  TEMPLATE_VOLID="$volid"
  msg_ok "Template: ${TEMPLATE_VOLID}"
}

# ── Container ───────────────────────────────────────────────────────────────
create_container() {
  CURRENT_STAGE="Container-Erstellung"
  local net="name=eth0,bridge=${BRIDGE}"
  if [[ -n "$STATIC_IP" ]]; then
    net+=",ip=${STATIC_IP}"
    if [[ -n "$GATEWAY" ]]; then net+=",gw=${GATEWAY}"; fi
  else
    net+=",ip=dhcp"
  fi

  local -a args=(
    "$CT_ID" "$TEMPLATE_VOLID"
    --hostname "$CT_HOSTNAME"
    --cores "$CORES"
    --memory "$RAM"
    --swap "$SWAP"
    --rootfs "${STORAGE}:${DISK}"
    --net0 "$net"
    --unprivileged "$UNPRIV"
    --features "nesting=1,keyctl=1"
    --onboot 1
    --start 1
    --tags "daily-stoic;stoic;reader"
    --description "Daily Stoic - German/English Stoic reader (PWA) - ${UPSTREAM_URL}"
  )
  if [[ -n "$CT_PASSWORD" ]]; then args+=(--password "$CT_PASSWORD"); fi

  msg_info "Erstelle Container ${CT_ID} (${CT_HOSTNAME}): ${CORES} vCPU, ${RAM} MB RAM, ${DISK} GB Disk, ${STORAGE}${STATIC_IP:+, IP ${STATIC_IP}}"
  pct create "${args[@]}"
  # PVE 9 setzt onboot nicht zuverlässig aus --onboot → explizit setzen und prüfen.
  pct set "$CT_ID" --onboot 1 >/dev/null 2>&1 || true
  msg_ok "Container ${CT_ID} erstellt und gestartet"
}

# ── Basis-Pakete im Container ───────────────────────────────────────────────
install_base() {
  CURRENT_STAGE="Basis-Pakete (nginx)"
  msg_info "Installiere nginx, curl, ca-certificates und tar im Container"
  ct_run <<'SCRIPT'
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive
export PATH="${PATH}:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
ok=0
for attempt in 1 2 3 4 5; do
  if apt-get update -qq -o Acquire::Retries=3 \
    && apt-get install -y -qq --no-install-recommends nginx curl ca-certificates tar gzip; then
    ok=1
    break
  fi
  echo "apt-Versuch ${attempt} fehlgeschlagen (evtl. Lock) – warte 10 s" >&2
  sleep 10
done
if [[ "$ok" -ne 1 ]]; then
  echo "apt-Installation nach 5 Versuchen fehlgeschlagen." >&2
  exit 1
fi
apt-get check >/dev/null
command -v nginx >/dev/null || { echo "nginx fehlt nach Installation." >&2; exit 1; }
nginx -v 2>&1 | head -n1
SCRIPT
  msg_ok "nginx und Werkzeuge installiert"
  pct exec "$CT_ID" -- timedatectl set-timezone "$TZ_NAME" >/dev/null 2>&1 || true
}

# ── Site aus dem Repo holen und atomar nach $SITE_DIR tauschen ──────────────
install_site() {
  CURRENT_STAGE="Site-Installation"
  msg_info "Lade ${REPO_OWNER}/${REPO_NAME} (${REPO_REF}) und entpacke site/"
  ct_run "$SITE_DIR" "$APP_DIR" "$TARBALL_URL" <<'SCRIPT'
set -Eeuo pipefail
export PATH="${PATH}:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
SITE_DIR="$1"; APP_DIR="$2"; URL="$3"

rm -rf /tmp/daily-stoic-fetch
mkdir -p /tmp/daily-stoic-fetch
if ! curl -fsSL --retry 3 --retry-delay 2 --max-time 180 "$URL" -o /tmp/daily-stoic-fetch/repo.tar.gz; then
  echo "Download fehlgeschlagen: $URL" >&2
  exit 1
fi
if ! tar -xzf /tmp/daily-stoic-fetch/repo.tar.gz -C /tmp/daily-stoic-fetch --strip-components=1; then
  echo "Archiv konnte nicht entpackt werden." >&2
  exit 1
fi
SRC="/tmp/daily-stoic-fetch/site"
if [[ ! -d "$SRC" ]]; then
  echo "site/ fehlt im Archiv (Inhalt: $(ls /tmp/daily-stoic-fetch | head -n 20 | tr '\n' ' '))." >&2
  exit 1
fi
for f in index.html app.js i18n.js styles.css sw.js manifest.webmanifest data/entries.de.json data/entries.en.json; do
  [[ -f "$SRC/$f" ]] || { echo "Datei fehlt im Site-Archiv: $f" >&2; exit 1; }
done

mkdir -p "$APP_DIR"
rm -rf "${SITE_DIR}.new" "${SITE_DIR}.old"
cp -a "$SRC" "${SITE_DIR}.new"
chown -R root:root "${SITE_DIR}.new"
find "${SITE_DIR}.new" -type d -exec chmod 755 {} +
find "${SITE_DIR}.new" -type f -exec chmod 644 {} +
if [[ -d "$SITE_DIR" ]]; then mv "$SITE_DIR" "${SITE_DIR}.old"; fi
mv "${SITE_DIR}.new" "$SITE_DIR"
rm -rf "${SITE_DIR}.old" /tmp/daily-stoic-fetch
echo "Site installiert: $SITE_DIR"
SCRIPT
  msg_ok "Site-Dateien installiert (${SITE_DIR})"
}

# ── nginx-Konfiguration schreiben und Dienst starten/neu starten ────────────
setup_nginx() {
  CURRENT_STAGE="nginx-Konfiguration"
  msg_info "Schreibe nginx-Konfiguration (Port ${PORT})"
  ct_run "$PORT" "$SITE_DIR" "$CONF_FILE" <<'SCRIPT'
set -Eeuo pipefail
export PATH="${PATH}:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
PORT="$1"; SITE_DIR="$2"; CONF_FILE="$3"

printf 'PORT=%s\n' "$PORT" > "$CONF_FILE"
chmod 644 "$CONF_FILE"

mkdir -p /etc/nginx/sites-available /etc/nginx/sites-enabled
cat > /etc/nginx/sites-available/daily-stoic <<'NGINX'
server {
    listen @@PORT@@;
    listen [::]:@@PORT@@;
    server_name _;

    root @@SITE_DIR@@;
    index index.html;
    charset utf-8;

    add_header X-Content-Type-Options "nosniff" always;
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;
    add_header Permissions-Policy "camera=(), microphone=(), geolocation=()" always;
    add_header Content-Security-Policy "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self'; connect-src 'self'; manifest-src 'self'; worker-src 'self'; base-uri 'none'; frame-ancestors 'none'" always;
    add_header Cache-Control "no-cache" always;

    location = /health {
        default_type text/plain;
        return 200 "ok";
    }
    location = /manifest.webmanifest {
        types { application/manifest+json webmanifest; }
        try_files $uri =404;
    }
    location / {
        try_files $uri $uri/ =404;
    }
    location ~ /\. {
        deny all;
    }
}
NGINX
sed -i "s|@@PORT@@|${PORT}|g; s|@@SITE_DIR@@|${SITE_DIR}|g" /etc/nginx/sites-available/daily-stoic
ln -sfn /etc/nginx/sites-available/daily-stoic /etc/nginx/sites-enabled/daily-stoic
rm -f /etc/nginx/sites-enabled/default

nginx -t
systemctl daemon-reload
systemctl enable nginx >/dev/null 2>&1 || true
systemctl restart nginx
SCRIPT
  msg_ok "nginx konfiguriert und neu gestartet (Port ${PORT})"
}

# ── Verifikation ────────────────────────────────────────────────────────────
verify() {
  CURRENT_STAGE="Verifikation"
  local ok=1 i http=000 body="/tmp/ds-health-$$.html" code
  local base="http://${CT_IP}:${PORT}"

  if pct exec "$CT_ID" -- systemctl is-active --quiet "$SERVICE_NAME"; then
    msg_ok "Service ${SERVICE_NAME} ist aktiv"
  else
    msg_err "Service ${SERVICE_NAME} ist NICHT aktiv"
    ok=0
  fi

  for (( i = 1; i <= 15; i++ )); do
    http=$(curl -sS -o "$body" -w '%{http_code}' --max-time 5 "${base}${HEALTH_PATH}" 2>/dev/null || true)
    [[ "$http" == "200" ]] && break
    sleep 1
  done
  if [[ "$http" == "200" ]] && grep -q 'ok' "$body" 2>/dev/null; then
    msg_ok "Healthcheck: ${base}${HEALTH_PATH} → HTTP 200 (ok)"
  else
    msg_err "Healthcheck fehlgeschlagen: HTTP ${http:-000} auf ${base}${HEALTH_PATH}"
    ok=0
  fi

  http=$(curl -sS -o "$body" -w '%{http_code}' --max-time 5 "${base}/" 2>/dev/null || true)
  if [[ "$http" == "200" ]] && grep -q 'Daily Stoic' "$body" 2>/dev/null; then
    msg_ok "Web-UI antwortet: ${base}/ → HTTP 200 (Daily Stoic)"
  else
    msg_err "Web-UI antwortet nicht korrekt: HTTP ${http:-000} auf ${base}/"
    ok=0
  fi
  rm -f "$body"

  for code in data/entries.de.json data/entries.en.json manifest.webmanifest sw.js; do
    http=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 "${base}/${code}" 2>/dev/null || true)
    if [[ "$http" == "200" ]]; then
      msg_ok "Asset ${code} → HTTP 200"
    else
      msg_err "Asset ${code} → HTTP ${http:-000}"
      ok=0
    fi
  done

  if (( ! ok )); then
    msg_err "---- Diagnose ----"
    pct exec "$CT_ID" -- systemctl status "$SERVICE_NAME" --no-pager -l 2>&1 | tail -n 25 >&2 || true
    pct exec "$CT_ID" -- nginx -t 2>&1 >&2 || true
    pct exec "$CT_ID" -- journalctl -u "$SERVICE_NAME" -n 60 --no-pager 2>&1 >&2 || true
    exit 1
  fi
}

# ── Zusammenfassung ─────────────────────────────────────────────────────────
site_version() {
  pct exec "$CT_ID" -- sed -n 's/.*"version":"\([^"]*\)".*/\1/p' "${SITE_DIR}/data/entries.de.json" 2>/dev/null | head -n1 | tr -d '\r' || true
}

summary() {
  local ver onboot rootfs cfg cores_now memory_now swap_now disk_info
  cfg=$(pct config "$CT_ID" 2>/dev/null || true)
  ver=$(site_version)
  onboot=$(printf '%s\n' "$cfg" | awk -F': ' '/^onboot:/{print $2; exit}' || true)
  rootfs=$(printf '%s\n' "$cfg" | awk -F': ' '/^rootfs:/{print $2; exit}' || true)
  cores_now=$(printf '%s\n' "$cfg" | awk -F': ' '/^cores:/{print $2; exit}' || true)
  memory_now=$(printf '%s\n' "$cfg" | awk -F': ' '/^memory:/{print $2; exit}' || true)
  swap_now=$(printf '%s\n' "$cfg" | awk -F': ' '/^swap:/{print $2; exit}' || true)
  disk_info=$(printf '%s\n' "$rootfs" | sed -n 's/.*size=\([^,]*\).*/\1/p')

  printf '\n'
  msg_ok "${APP_DISPLAY} wurde erfolgreich installiert."
  printf '  URL       : %shttp://%s:%s/%s\n' "$GN" "$CT_IP" "$PORT" "$CL"
  printf '  CTID      : %s (%s)\n' "$CT_ID" "$CT_HOSTNAME"
  printf '  App       : %s – deutsche Ausgabe, EN/DE-Umschalter in der Kopfzeile\n' "$APP_DISPLAY"
  printf '  Version   : %s (Site-Stand)\n' "${ver:-unbekannt}"
  printf '  Ressourcen: %s vCPU, %s MB RAM, %s MB Swap, %s Disk\n' "${cores_now:-$CORES}" "${memory_now:-$RAM}" "${swap_now:-$SWAP}" "${disk_info:-${DISK}G}"
  printf '  Storage   : %s\n' "${rootfs:-${STORAGE:-unbekannt}}"
  printf '  onboot    : %s\n' "${onboot:-?}"
  if [[ -n "$CT_PASSWORD" ]]; then
    printf '  Root-PW   : %s (nur hier sichtbar, nicht im Log – nach dem ersten Login ändern!)\n' "$CT_PASSWORD"
  fi
  printf '  Update    : %s -- --update --id %s\n' "$ONE_LINER" "$CT_ID"
  printf '  Status    : %s -- --status --id %s\n' "$ONE_LINER" "$CT_ID"
  printf '  Entfernen : %s -- --uninstall --id %s --yes\n' "$ONE_LINER" "$CT_ID"
  printf '  Konsole   : pct enter %s\n' "$CT_ID"
  printf '  Hinweis   : PWA-Install („Zum Home-Bildschirm“) und Offline-Cache brauchen\n'
  printf '              HTTPS oder localhost (Secure Context). Über http://IP:%s ist\n' "$PORT"
  printf '              die App voll nutzbar; Offline/Home-Screen per HTTPS-Reverse-Proxy.\n'
}

# ── Update / Status / Uninstall ─────────────────────────────────────────────
detect_port() {
  local p=""
  p=$(pct exec "$CT_ID" -- sed -n 's/^PORT=\([0-9][0-9]*\).*/\1/p' "$CONF_FILE" 2>/dev/null | head -n1 | tr -d '\r' || true)
  if [[ "$p" =~ ^[0-9]+$ ]]; then printf '%s\n' "$p"; else printf '%s\n' "$PORT"; fi
}

resolve_existing_ct() {
  if [[ -z "$CT_ID" ]]; then
    CT_ID=$(find_ct_by_hostname || true)
  fi
  if [[ -z "$CT_ID" ]]; then
    msg_err "Keine ${APP_DISPLAY}-Installation gefunden (Hostname '${CT_HOSTNAME}'). Mit --id <CTID> angeben."
    exit 1
  fi
  validate_ctid_format "$CT_ID" || exit 1
  if ! ct_exists "$CT_ID"; then
    msg_err "Container ${CT_ID} existiert nicht."
    exit 1
  fi
  local host
  host=$(ct_hostname "$CT_ID")
  if [[ "$host" != "$CT_HOSTNAME" ]]; then
    msg_err "Container ${CT_ID} gehört zu '${host}', nicht zu ${APP_DISPLAY} (Hostname '${CT_HOSTNAME}'). Nichts geändert."
    exit 1
  fi
}

update_script() {
  CURRENT_STAGE="Update"
  resolve_existing_ct
  if ! ct_running "$CT_ID"; then
    msg_info "Starte Container ${CT_ID}"
    pct start "$CT_ID"
  fi
  wait_for_container
  CURRENT_STAGE="Update"
  if (( ! PORT_EXPLICIT )); then
    PORT=$(detect_port)
  fi

  msg_info "Aktualisiere ${APP_DISPLAY} aus ${REPO_OWNER}/${REPO_NAME} (${REPO_REF})"
  install_site
  setup_nginx
  verify
  msg_ok "Update abgeschlossen."
}

status_script() {
  CURRENT_STAGE="Status"
  resolve_existing_ct

  local running=0 state onboot rootfs svc="-" http="-" health="-" ip="" ver
  if ct_running "$CT_ID"; then running=1; fi
  state=$(pct status "$CT_ID" 2>/dev/null | awk '{print $2}' || true)
  onboot=$(pct config "$CT_ID" 2>/dev/null | awk -F': ' '/^onboot:/{print $2; exit}' || true)
  rootfs=$(pct config "$CT_ID" 2>/dev/null | awk -F': ' '/^rootfs:/{print $2; exit}' || true)

  printf '%s – Status\n' "$APP_DISPLAY"
  printf '  CTID      : %s (%s)\n' "$CT_ID" "$(ct_hostname "$CT_ID")"
  printf '  Zustand   : %s\n' "${state:-unbekannt}"
  printf '  onboot    : %s\n' "${onboot:-?}"
  printf '  rootfs    : %s\n' "${rootfs:-?}"

  if (( running )); then
    ip=$(get_ct_ip "$CT_ID" || true)
    svc=$(pct exec "$CT_ID" -- systemctl is-active "$SERVICE_NAME" 2>/dev/null | tr -d '\r' || true)
    if (( ! PORT_EXPLICIT )); then
      PORT=$(detect_port)
    fi
    ver=$(site_version)
    http=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
      "http://${ip}:${PORT}/" 2>/dev/null || true)
    health=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
      "http://${ip}:${PORT}${HEALTH_PATH}" 2>/dev/null || true)
    printf '  IP        : %s\n' "${ip:-?}"
    printf '  Service   : %s (nginx)\n' "${svc:-unknown}"
    printf '  HTTP /    : %s\n' "${http:-000}"
    printf '  Health    : %s\n' "${health:-000}"
    printf '  URL       : http://%s:%s/\n' "$ip" "$PORT"
    printf '  Version   : %s\n' "${ver:-?}"
    if [[ "$svc" == "active" && "$http" == "200" && "$health" == "200" ]]; then
      exit 0
    fi
    exit 1
  fi
  printf '  IP        : - (Container gestoppt)\n'
  printf '  Service   : - (Container gestoppt)\n'
  printf '  Hinweis   : Das Lesebuch ist unter seiner letzten IP erreichbar, sobald der CT läuft.\n'
  exit 0
}

uninstall_script() {
  CURRENT_STAGE="Deinstallation"
  resolve_existing_ct
  local host
  host=$(ct_hostname "$CT_ID")
  if (( ! YES )); then
    if (( NON_INTERACTIVE )); then
      msg_err "Zum Löschen in nicht-interaktiver Ausführung --yes angeben."
      exit 1
    fi
    if ! ask_yes_no "Container ${CT_ID} (${host}) wirklich stoppen und löschen?" n; then
      msg_info "Abgebrochen – nichts geändert."
      exit 0
    fi
  fi
  if ct_running "$CT_ID"; then
    msg_info "Stoppe Container ${CT_ID}"
    pct stop "$CT_ID"
  fi
  pct destroy "$CT_ID" --purge
  msg_ok "Container ${CT_ID} (${host}) gelöscht."
  msg_info "Notizen und gemerkte Tage im Browser bleiben erhalten, solange du dieselbe Adresse (Host:Port) nutzt."
}

# ── Hauptablauf ─────────────────────────────────────────────────────────────
main() {
  require_root
  validate_inputs

  case "$MODE" in
    update)
      update_script
      summary
      exit 0
      ;;
    status)
      status_script
      ;;
    uninstall)
      uninstall_script
      exit 0
      ;;
  esac

  # Installationsmodus: CT-ID bestimmen (--force findet den eigenen Container).
  if (( FORCE_RECREATE )) && [[ -z "$CT_ID" ]]; then
    CT_ID=$(find_ct_by_hostname || true)
  fi
  if [[ -z "$CT_ID" ]]; then
    CT_ID=$(next_free_id)
  fi

  if (( ! NON_INTERACTIVE )); then
    local input
    ask "Container-ID" "$CT_ID" input
    while ! validate_ctid_format "$input"; do
      ask "Container-ID" "$CT_ID" input
    done
    CT_ID="$input"

    if (( ! FORCE_RECREATE )) && ct_exists "$CT_ID"; then
      if [[ "$(ct_hostname "$CT_ID")" == "$CT_HOSTNAME" ]]; then
        if ask_yes_no "Container ${CT_ID} (${CT_HOSTNAME}) existiert bereits – Update durchführen?" y; then
          update_script
          summary
          exit 0
        fi
        msg_info "Kein Update gewünscht – beende."
        exit 0
      fi
      msg_err "Container-ID ${CT_ID} ist bereits belegt (Name: $(ct_hostname "$CT_ID"))."
      exit 1
    fi

    ask "CPU-Kerne" "$CORES" CORES
    ask "RAM in MB" "$RAM" RAM
    ask "Disk in GB" "$DISK" DISK
    if ask_yes_no "Unprivileged Container (empfohlen)?" y; then
      UNPRIV=1
    else
      UNPRIV=0
      msg_warn "Privileged Container: mehr Rechte im Host-Kernel. Nur wenn die App es zwingend braucht."
    fi
    ask "Statische IP (CIDR, leer = DHCP)" "$STATIC_IP" STATIC_IP
    if [[ -n "$STATIC_IP" ]]; then
      ask "Gateway" "$GATEWAY" GATEWAY
    fi
    ask_password "Root-Passwort für Container ${CT_ID}" CT_PASSWORD
    validate_inputs
  fi

  # --force: eigenen Container löschen und frisch aufsetzen.
  if (( FORCE_RECREATE )) && ct_exists "$CT_ID"; then
    if [[ "$(ct_hostname "$CT_ID")" != "$CT_HOSTNAME" ]]; then
      msg_err "Container-ID ${CT_ID} gehört nicht zu ${APP_DISPLAY} (Name: $(ct_hostname "$CT_ID")) – --force löscht nur eigene Container."
      exit 1
    fi
    msg_warn "--force: Container ${CT_ID} (${CT_HOSTNAME}) wird gelöscht und neu angelegt."
    if (( ! YES )); then
      if (( NON_INTERACTIVE )); then
        msg_err "--force löscht Container ${CT_ID}. In nicht-interaktiver Ausführung zusätzlich --yes angeben."
        exit 1
      fi
      if ! ask_yes_no "Container ${CT_ID} wirklich löschen und neu installieren?" n; then
        msg_info "Abgebrochen – nichts geändert."
        exit 0
      fi
    fi
    if ct_running "$CT_ID"; then
      msg_info "Stoppe Container ${CT_ID}"
      pct stop "$CT_ID" >/dev/null 2>&1 || true
    fi
    pct destroy "$CT_ID" --purge
    msg_ok "Container ${CT_ID} gelöscht (--force)"
  fi

  # Idempotenz: existierender Container → Update anbieten (bzw. Fehler bei fremdem CT).
  if ct_exists "$CT_ID"; then
    if [[ "$(ct_hostname "$CT_ID")" == "$CT_HOSTNAME" ]]; then
      msg_warn "Container ${CT_ID} (${CT_HOSTNAME}) existiert bereits."
      if (( NON_INTERACTIVE )) || ask_yes_no "Update von ${APP_DISPLAY} in ${CT_ID} durchführen?" y; then
        update_script
        summary
        exit 0
      fi
      msg_info "Kein Update gewünscht – beende."
      exit 0
    fi
    msg_err "Container-ID ${CT_ID} ist bereits belegt (Name: $(ct_hostname "$CT_ID"))."
    exit 1
  fi
  validate_ctid_free "$CT_ID" || exit 1

  if (( UNPRIV == 0 )); then
    msg_warn "Unprivileged=0 gewählt – mehr Host-Angriffsfläche."
  fi
  if [[ -z "$CT_PASSWORD" ]]; then
    CT_PASSWORD=$(openssl rand -base64 12)
  fi

  select_storage
  select_template
  create_container
  wait_for_container
  install_base
  install_site
  setup_nginx
  verify
  summary
}

main "$@"
