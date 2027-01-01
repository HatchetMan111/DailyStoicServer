#!/usr/bin/env bash
# =============================================================================
#  🏛️  DailyStoicServer – Mock-Harness
#  Testet install/dailystoic.sh gegen eine gemockte Proxmox- und
#  Container-Umgebung (unshare -rm, Fake-Binaries für Host + CT).
#  Usage: bash harness/run.sh [-v]   (Exit 0 = alle Cases grün)
# =============================================================================
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(dirname "$HERE")
SCRIPT="$ROOT/install/dailystoic.sh"
NGINX_SOURCE="$ROOT/deploy/dailystoic.nginx.conf"
[[ -f "$SCRIPT" ]] || { echo "✘ Installer nicht gefunden: $SCRIPT"; exit 1; }
command -v unshare >/dev/null 2>&1 || { echo "✘ unshare fehlt (util-linux)"; exit 1; }

MK=$(mktemp -d /tmp/ds-harness.XXXXXX)
KEEP="${HARNESS_KEEP:-0}"
cleanup() {
    if [[ "$KEEP" == "1" ]]; then echo "(Behalten: $MK)"; else rm -rf "$MK"; fi
}
trap cleanup EXIT

HS="$MK/state"
HOSTBIN="$MK/bin-host"
INNERBIN="$MK/bin-inner"
CASES="$MK/cases"
CT_IP="10.120.5.42"
VERBOSE="${HARNESS_VERBOSE:-0}"
mkdir -p "$HS/templates" "$HOSTBIN" "$INNERBIN" "$CASES" \
         "$MK/etc/systemd/system" "$MK/var/log" "$MK/root" "$MK/tmp" \
         "$MK/opt" "$MK/usr/bin" "$MK/tar"

PASSED=0; FAILED=0; CUR_NAME=""; CUR_DIR=""; CASE_N=0

pass() { PASSED=$((PASSED+1)); echo "  ✔ $CUR_NAME – $1"; }
fail() { FAILED=$((FAILED+1)); echo "  ✘ $CUR_NAME – $1"; [[ -n "${2:-}" ]] && echo "      ↳ $2"; }
t()    { CASE_N=$((CASE_N+1)); CUR_NAME="$1"; CUR_DIR="$CASES/case.$(printf %02d "$CASE_N")"; mkdir -p "$CUR_DIR"; }

assert_exit() {
    local want="$1" got="$2"
    if [[ "$got" == "$want" ]]; then pass "exit=$got (erwartet $want)"
    else fail "exit=$got, erwartet $want"; [[ "$VERBOSE" == "1" ]] && dump_case; fi
}
assert_nonzero() {
    local got="$1"
    if [[ "$got" != "0" ]]; then pass "exit=$got (≠0, erwartet)"
    else fail "exit=0, Fehler erwartet"; fi
}
assert_out() {
    if /bin/grep -qF -- "$1" "$CUR_DIR/out.log" 2>/dev/null; then pass "Ausgabe enthält: $1"
    else fail "Ausgabe enthält NICHT: $1"; [[ "$VERBOSE" == "1" ]] && dump_case; fi
}
assert_out_re() {
    if /bin/grep -qE -- "$1" "$CUR_DIR/out.log" 2>/dev/null; then pass "Ausgabe matcht: $1"
    else fail "Ausgabe matcht NICHT: $1"; fi
}
assert_no_out() {
    if /bin/grep -qF -- "$1" "$CUR_DIR/out.log" 2>/dev/null; then fail "Ausgabe enthält (sollte nicht): $1"
    else pass "Ausgabe enthält nicht: $1"; fi
}
assert_file() {
    if [[ -f "$1" ]]; then pass "Datei: ${1#"$MK"}"
    else fail "Datei fehlt: ${1#"$MK"}"; fi
}
assert_no_file() {
    if [[ ! -e "$1" ]]; then pass "Datei fehlt (korrekt): ${1#"$MK"}"
    else fail "Datei existiert (sollte nicht): ${1#"$MK"}"; fi
}
assert_fcontains() {
    if [[ -f "$1" ]] && /bin/grep -qF -- "$2" "$1"; then pass "$(basename "$1") enthält: $2"
    else fail "$(basename "$1") enthält NICHT: $2"; fi
}
assert_no_fcontains() {
    if [[ -f "$1" ]] && /bin/grep -qF -- "$2" "$1"; then fail "$(basename "$1") enthält (sollte nicht): $2"
    else pass "$(basename "$1") enthält nicht (korrekt): $2"; fi
}
assert_calls() {
    local want="$1" needle="$2" got
    got=$(/bin/grep -cF -- "$needle" "$HS/calls.log" 2>/dev/null || true)
    if [[ "$got" -ge "$want" ]]; then pass "Calls ≥$want: $needle (ist $got)"
    else fail "Calls <$want: $needle (ist $got)"; fi
}
assert_no_calls() {
    local needle="$1" got
    got=$(/bin/grep -cF -- "$needle" "$HS/calls.log" 2>/dev/null || true)
    if [[ "$got" -eq 0 ]]; then pass "Calls 0: $needle"
    else fail "Calls >0 (unerwartet): $needle (ist $got)"; fi
}
dump_case() {
    echo "---- out.log ($CUR_NAME) ----"; tail -n 120 "$CUR_DIR/out.log" 2>/dev/null
    echo "---- calls.log ----"; tail -n 80 "$HS/calls.log" 2>/dev/null
}

# ── Echte Binaries verlinken (env -i meidet Profil-Wrapper wie grep→ugrep) ──
realbin() { env -i /bin/sh -c "command -v $1" || { echo "✘ real binary fehlt: $1"; exit 1; }; }
REAL_SLEEP=$(realbin sleep)
link_real() {
    local dest="$1"; shift
    local b
    for b in "$@"; do ln -sf "$(realbin "$b")" "$dest/$b"; done
}
link_real "$HOSTBIN" bash sh env awk sed grep cut head tail tr od mktemp tee openssl \
    seq cat mv cp rm mkdir chmod dirname basename sort uniq readlink date printf ls touch \
    stat id uname hostname wc sha256sum ln base64 diff find xargs
ln -sf "$MK/mock-curl"  "$HOSTBIN/curl"
ln -sf "$MK/mock-pct"   "$HOSTBIN/pct"
ln -sf "$MK/mock-qm"    "$HOSTBIN/qm"
ln -sf "$MK/mock-pvesh" "$HOSTBIN/pvesh"
ln -sf "$MK/mock-pveam" "$HOSTBIN/pveam"
ln -sf "$MK/mock-pvesm" "$HOSTBIN/pvesm"
ln -sf "$MK/mock-dpkg"  "$HOSTBIN/dpkg"
ln -sf "$MK/mock-sleep" "$HOSTBIN/sleep"

# Inner-Fakebin: nacktes Debian – nginx/curl werden erst durch apt „installiert".
link_real "$INNERBIN" bash sh env awk sed grep cut head tail tr od seq cat mv cp rm \
    mkdir chmod dirname basename sort uniq printf ls touch readlink stat uname \
    tee openssl wc ln base64 mktemp sha256sum find tar gzip
ln -sf "$MK/mock-sleep"      "$INNERBIN/sleep"
ln -sf "$MK/mock-aptget"     "$INNERBIN/apt-get"
ln -sf "$MK/mock-systemctl"  "$INNERBIN/systemctl"
ln -sf "$MK/mock-journalctl" "$INNERBIN/journalctl"
ln -sf "$MK/mock-ip"         "$INNERBIN/ip"
ln -sf "$MK/mock-timedatectl" "$INNERBIN/timedatectl"
ln -sf "$MK/mock-chown"      "$INNERBIN/chown"

# ── Fixture-Archiv aus dem echten site/ bauen ───────────────────────────────
build_fixture() {
    rm -rf "$MK/tar/DailyStoicServer-main"
    mkdir -p "$MK/tar/DailyStoicServer-main"
    cp -a "$ROOT/site" "$MK/tar/DailyStoicServer-main/site"
    "$REAL_TAR" --owner=0 --group=0 --numeric-owner -czf "$MK/fixture-repo.tar.gz" -C "$MK/tar" DailyStoicServer-main
}
REAL_TAR=$(realbin tar)
build_fixture

# ══════════════════════════ Mock-Binaries ══════════════════════════════════
cat > "$MK/mock-sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

cat > "$MK/mock-dpkg" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
if [[ "${1:-}" == "--print-architecture" ]]; then
    cat "$HS/arch" 2>/dev/null || echo amd64
    exit 0
fi
exit 0
EOF

cat > "$MK/mock-pvesh" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?HARNESS_STATE fehlt}"
echo "pvesh $*" >> "$HS/calls.log"
if [[ "${1:-}" == "get" && "${2:-}" == "/cluster/nextid" ]]; then
    cat "$HS/nextid" 2>/dev/null || echo 125
    exit 0
fi
exit 0
EOF

cat > "$MK/mock-qm" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
echo "qm $*" >> "$HS/calls.log"
case "${1:-}" in
    list) printf '      VMID NAME                 STATUS     MEM(MB)    BOOTDISK(GB) PID\n'; cat "$HS/qm_list" 2>/dev/null; exit 0 ;;
    status) if /bin/grep -qE "^[[:space:]]*${2:-}[[:space:]]" "$HS/qm_list" 2>/dev/null; then exit 0; else exit 2; fi ;;
    *) exit 0 ;;
esac
EOF

cat > "$MK/mock-pvesm" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
echo "pvesm $*" >> "$HS/calls.log"
if [[ "$*" == *vztmpl* ]]; then
    if [[ -f "$HS/pvesm_vztmpl_rows" ]]; then cat "$HS/pvesm_vztmpl_rows"; else
        printf 'Name             Type     Status     Total (KiB)      Used (KiB) Available (KiB)        %%\n'
        printf 'local             dir     active        71126168        57067412        14058756   80.23%%\n'
    fi
    exit 0
fi
if [[ -f "$HS/pvesm_rows" ]]; then cat "$HS/pvesm_rows"; exit 0; fi
cat <<'ROWS'
Name             Type     Status     Total (KiB)      Used (KiB) Available (KiB)        %
local             dir     active        71126168        57067400        10400016   80.23%
local-lvm     lvmthin     active       165195776       131033289        34162486   79.32%
ROWS
EOF

cat > "$MK/mock-pveam" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
echo "pveam $*" >> "$HS/calls.log"
sub="${1:-}"
case "$sub" in
    update) exit 0 ;;
    available)
        if [[ -f "$HS/pveam_available" ]]; then cat "$HS/pveam_available"; else
            printf 'system debian-13-standard_13.6-1_amd64.tar.zst\n'
            printf 'system debian-13-standard_13.6-1_arm64.tar.zst\n'
            printf 'system debian-12-standard_12.12-1_amd64.tar.zst\n'
        fi
        exit 0 ;;
    list)
        for f in "$HS/templates"/*; do
            [[ -e "$f" ]] || continue
            printf 'local:vztmpl/%s  123.93MB\n' "$(basename "$f")"
        done
        exit 0 ;;
    download)
        [[ -f "$HS/pveam_download_fail" ]] && exit 1
        tpl="${*: -1}"
        touch "$HS/templates/$tpl"
        exit 0 ;;
    *) exit 0 ;;
esac
EOF

cat > "$MK/mock-pct" <<'EOF'
#!/usr/bin/env bash
# pct-Mock: State in $HARNESS_STATE, Mock-Root = dirname davon
set -u
HS="${HARNESS_STATE:?HARNESS_STATE fehlt}"
MK="$(dirname "$HS")"
echo "pct $*" >> "$HS/calls.log"
cmd="${1:-}"; id="${2:-}"
if [[ $# -gt 0 ]]; then shift; fi
if [[ $# -gt 0 ]]; then shift; fi

case "$cmd" in
    list)
        printf 'VMID       Status     Lock Name\n'
        [[ -s "$HS/ct_list" ]] && cat "$HS/ct_list"
        exit 0 ;;
    status)
        f="$HS/ct_${id}.status"
        [[ -f "$f" ]] || exit 2
        echo "status: $(cat "$f")"; exit 0 ;;
    config)
        [[ -f "$HS/ct_${id}.status" ]] || exit 2
        echo "hostname: $(cat "$HS/ct_${id}.hostname" 2>/dev/null || echo ct-$id)"
        echo "onboot: $(cat "$HS/ct_${id}.onboot" 2>/dev/null || echo 0)"
        echo "cores: $(cat "$HS/ct_${id}.cores" 2>/dev/null || echo 1)"
        echo "memory: $(cat "$HS/ct_${id}.memory" 2>/dev/null || echo 512)"
        echo "swap: $(cat "$HS/ct_${id}.swap" 2>/dev/null || echo 512)"
        echo "rootfs: $(cat "$HS/ct_${id}.rootfs" 2>/dev/null || echo local:$id/vm-$id-disk-0,size=4G)"
        exit 0 ;;
    set)
        for a in "$@"; do
            case "$a" in
                --onboot) prev=1 ;;
                *) if [[ "${prev:-}" == "1" ]]; then echo "$a" > "$HS/ct_${id}.onboot"; fi; prev="" ;;
            esac
        done
        exit 0 ;;
    create)
        if [[ -f "$HS/create_fail" ]]; then echo "mock: create fehlgeschlagen" >&2; exit 255; fi
        tmpl="$1"; shift
        tmpl_base="${tmpl##*/}"
        if [[ ! -f "$HS/templates/$tmpl_base" ]]; then
            echo "mock: Template $tmpl nicht vorhanden" >&2; exit 2
        fi
        hostname="ct-$id"; rootfs="local:$id/vm-$id-disk-0,size=4G"
        cores="1"; memory="512"; swap="512"
        prev=""
        for a in "$@"; do
            case "$prev" in
                --hostname) hostname="$a" ;;
                --cores)    cores="$a" ;;
                --memory)   memory="$a" ;;
                --swap)     swap="$a" ;;
                --rootfs)   st="${a%%:*}"; sz="${a##*:}"; rootfs="${st}:${id}/vm-${id}-disk-0,size=${sz}G" ;;
            esac
            prev="$a"
        done
        { echo "TEMPLATE=$tmpl"; printf 'ARGS=%s\n' "$*"; } > "$HS/ct_${id}.create"
        echo "$id running $hostname" >> "$HS/ct_list"
        echo "running" > "$HS/ct_${id}.status"
        echo "$hostname" > "$HS/ct_${id}.hostname"
        # PVE-9-Eigenheit: --onboot wird beim create ignoriert; erst `pct set` wirkt.
        echo "0" > "$HS/ct_${id}.onboot"
        echo "$cores" > "$HS/ct_${id}.cores"
        echo "$memory" > "$HS/ct_${id}.memory"
        echo "$swap" > "$HS/ct_${id}.swap"
        echo "$rootfs" > "$HS/ct_${id}.rootfs"
        exit 0 ;;
    start)
        [[ -f "$HS/ct_${id}.status" ]] || { echo "mock: CT $id unbekannt" >&2; exit 2; }
        echo "running" > "$HS/ct_${id}.status"
        /bin/sed -i "s|^$id .*|$id running $(cat "$HS/ct_${id}.hostname" 2>/dev/null || echo ct-$id)|" "$HS/ct_list"
        exit 0 ;;
    stop)
        [[ -f "$HS/ct_${id}.status" ]] || { echo "mock: CT $id unbekannt" >&2; exit 2; }
        echo "stopped" > "$HS/ct_${id}.status"
        /bin/sed -i "s|^$id .*|$id stopped $(cat "$HS/ct_${id}.hostname" 2>/dev/null || echo ct-$id)|" "$HS/ct_list"
        exit 0 ;;
    destroy)
        /bin/sed -i "/^$id /d" "$HS/ct_list"
        rm -f "$HS/ct_${id}".status "$HS/ct_${id}".create "$HS/ct_${id}".hostname \
              "$HS/ct_${id}".onboot "$HS/ct_${id}".cores "$HS/ct_${id}".memory \
              "$HS/ct_${id}".swap "$HS/ct_${id}".rootfs "$HS/nginx_active"
        exit 0 ;;
    exec)
        if [[ "${1:-}" == "--" ]]; then shift; fi
        if [[ ! -f "$HS/ct_${id}.status" || "$(cat "$HS/ct_${id}.status" 2>/dev/null)" != "running" ]]; then
            echo "mock: CT $id läuft nicht" >&2
            echo "pct exec $id (ABGELEHNT – CT gestoppt)" >> "$HS/calls.log"
            exit 255
        fi
        if [[ -f "$HS/exec_fail" ]]; then echo "mock: exec erzwingt Fehler" >&2; exit 255; fi
        INNERBIN="$MK/bin-inner"
        rewrite_path() {
            local a="$1"
            case "$a" in "$MK"/*|"$MK") printf '%s' "$a"; return ;; esac
            a="${a//\/tmp\//$MK/tmp/}"
            a="${a//\/opt\/daily-stoic/$MK/opt/daily-stoic}"
            a="${a//\/etc\//$MK/etc/}"
            a="${a//\/var\/log\//$MK/var/log/}"
            a="${a//\/root\//$MK/root/}"
            printf '%s' "$a"
        }
        newargs=()
        for a in "$@"; do newargs+=("$(rewrite_path "$a")"); done
        exec env -i PATH="$INNERBIN" HARNESS_STATE="$HS" MKROOT="$MK" \
            HOME=/root TERM=dumb LANG=C.UTF-8 "${newargs[@]}"
        ;;
    enter|rollback|reboot|snapshot|resize|move)
        exit 0 ;;
    *)
        echo "mock-pct: unbekannter Befehl $cmd" >&2; exit 1 ;;
esac
EOF

cat > "$MK/mock-curl" <<'EOF'
#!/usr/bin/env bash
# curl-Mock: Repo-Tarball (CT), Health-/Asset-Checks (Host + CT)
set -u
HS="${HARNESS_STATE:?HS fehlt}"
MK="$(dirname "$HS")"
orig="$*"
url=""; outfile=""; writefmt=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o|--output) outfile="${2:-}"; shift 2 ;;
        -w|--write-out) writefmt="${2:-}"; shift 2 ;;
        --max-time|-m|--connect-timeout|-H|--header|--retry|--retry-delay) shift 2 ;;
        -*) shift ;;
        *) url="$1"; shift ;;
    esac
done
echo "curl $orig" >> "$HS/calls.log" 2>/dev/null || true
[[ -n "$url" ]] && echo "$url" >> "$HS/curl_urls.log" 2>/dev/null || true

emit() { # code bodyfile|-
    local code="$1" body="$2"
    if [[ -n "$outfile" && "$outfile" != "/dev/null" && "$body" != "-" ]]; then
        printf '%s\n' "$body" > "$outfile"
    fi
    if [[ "$writefmt" == *http_code* ]]; then printf '%s' "$code"; fi
}

case "$url" in
    https://github.com/HatchetMan111/DailyStoicServer/archive/refs/heads/main.tar.gz)
        if [[ -f "$HS/tarball_fail" ]]; then emit 000 -; exit 22; fi
        if [[ -n "$outfile" && "$outfile" != "/dev/null" ]]; then cp "$MK/fixture-repo.tar.gz" "$outfile"; fi
        emit 200 -
        exit 0 ;;
esac

if [[ "$url" == "http://10.120.5.42:"* ]]; then
    rest="${url#http://10.120.5.42:}"
    path="/${rest#*/}"
    if [[ -f "$HS/health_fail" || ! -f "$HS/nginx_active" ]]; then
        emit 000 -; exit 7
    fi
    case "$path" in
        /)                          emit 200 '<!doctype html><title>Daily Stoic – Tägliche Stoa</title>'; exit 0 ;;
        /health)                    emit 200 'ok'; exit 0 ;;
        /data/entries.de.json)      emit 200 '{"version":"testver0001","months":[]}'; exit 0 ;;
        /data/entries.en.json)      emit 200 '{"version":"testver0001","months":[]}'; exit 0 ;;
        /manifest.webmanifest)      emit 200 '{"name":"Daily Stoic"}'; exit 0 ;;
        /sw.js)                     emit 200 'const VERSION = "testver0001";'; exit 0 ;;
        *)                          emit 200 '{}'; exit 0 ;;
    esac
fi

echo "curl mock: unerwartete URL: ${url:-<leer>}" >&2
exit 22
EOF

cat > "$MK/mock-aptget" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
MK="$(dirname "$HS")"
INNERBIN_DIR="$MK/bin-inner"
echo "apt-get $*" >> "$HS/calls.log"
if [[ "${1:-}" == "install" ]]; then
    for a in "$@"; do
        case "$a" in
            curl)   ln -sf "$MK/mock-curl"  "$INNERBIN_DIR/curl" ;;
            nginx)  ln -sf "$MK/mock-nginx" "$INNERBIN_DIR/nginx" ;;
            ca-certificates) mkdir -p "$MK/etc/ssl/certs"; touch "$MK/etc/ssl/certs/ca-certificates.crt" ;;
        esac
        case "$a" in
            curl|nginx|ca-certificates|tar|gzip) echo "$a" >> "$HS/apt_packages.log" ;;
        esac
    done
fi
exit 0
EOF

cat > "$MK/mock-nginx" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
MK="$(dirname "$HS")"
echo "nginx $*" >> "$HS/calls.log"
case "${1:-}" in
    -v) echo "nginx version: nginx/1.26.3" >&2; exit 0 ;;
    -t)
        conf="$MK/etc/nginx/sites-available/daily-stoic"
        [[ -f "$conf" ]] || { echo "nginx: Konfiguration fehlt" >&2; exit 1; }
        if [[ -f "$HS/nginx_fail" ]]; then echo "nginx: configuration file test failed" >&2; exit 1; fi
        /bin/grep -q "server_name _;" "$conf" || { echo "nginx: server_name fehlt" >&2; exit 1; }
        echo "nginx: configuration file $conf test is successful" >&2
        exit 0 ;;
    *) exit 0 ;;
esac
EOF

cat > "$MK/mock-systemctl" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
echo "systemctl $*" >> "$HS/calls.log"
sub="${1:-}"; shift || true
quiet=0; svc=""
for a in "$@"; do
    case "$a" in
        --quiet|-q) quiet=1 ;;
        -*) ;;
        *) [[ -z "$svc" ]] && svc="$a" ;;
    esac
done
[[ "$svc" == *.service ]] && svc="${svc%.service}"
case "$sub" in
    daemon-reload) exit 0 ;;
    enable) echo "${svc:-unknown}" >> "$HS/enabled_units"; exit 0 ;;
    restart)
        touch "$HS/nginx_active"
        echo "restart $svc" >> "$HS/restarts.log"
        exit 0 ;;
    start) touch "$HS/nginx_active"; exit 0 ;;
    stop) rm -f "$HS/nginx_active"; exit 0 ;;
    is-active)
        if [[ "$svc" == "nginx" && -f "$HS/nginx_active" ]]; then
            (( quiet )) || echo "active"; exit 0
        fi
        (( quiet )) || echo "inactive"; exit 3 ;;
    is-enabled) exit 0 ;;
    status) echo "mock: ${svc:-unknown} active (mock)"; exit 0 ;;
    *) exit 0 ;;
esac
EOF

cat > "$MK/mock-journalctl" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
echo "journalctl $*" >> "$HS/calls.log"
echo "-- mock journalctl output --"
exit 0
EOF

cat > "$MK/mock-ip" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
if [[ "${1:-}" == "-4" ]]; then
    echo "2: eth0    inet $(cat "$HS/ct_ip" 2>/dev/null || echo 10.120.5.42)/24 brd 10.120.5.255 scope global eth0"
    exit 0
fi
exit 0
EOF

cat > "$MK/mock-timedatectl" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
echo "timedatectl $*" >> "$HS/calls.log"
exit 0
EOF

cat > "$MK/mock-chown" <<'EOF'
#!/usr/bin/env bash
set -u
HS="${HARNESS_STATE:?}"
echo "chown $*" >> "$HS/calls.log"
exit 0
EOF

chmod +x "$MK"/mock-* "$HOSTBIN"/* "$INNERBIN"/* 2>/dev/null || true

# ── Runner ─────────────────────────────────────────────────────────────────
reset_state() {
    rm -rf "$HS" "$MK/opt/daily-stoic" "$MK/etc/nginx" "$MK/etc/daily-stoic.conf" \
           "$MK/etc/systemd/system" "$MK/var/log" "$MK/root" "$MK/tmp" "$MK/usr/bin"
    mkdir -p "$HS/templates" "$MK/opt" "$MK/etc/systemd/system" "$MK/var/log" \
             "$MK/root" "$MK/tmp" "$MK/usr/bin" "$MK/etc/ssl/certs"
    echo "$CT_IP" > "$HS/ct_ip"
    echo "125" > "$HS/nextid"
    echo "amd64" > "$HS/arch"
    : > "$HS/ct_list"
    : > "$HS/qm_list"
    touch "$HS/templates/debian-13-standard_13.6-1_amd64.tar.zst"
    touch "$HS/templates/debian-12-standard_12.12-1_amd64.tar.zst"
    touch "$MK/etc/ssl/certs/ca-certificates.crt"
    rm -f "$INNERBIN/curl" "$INNERBIN/nginx"
    rm -f "$HS"/calls.log "$HS"/curl_urls.log "$HS"/apt_packages.log "$HS"/restarts.log \
          "$HS"/enabled_units "$HS"/create_fail "$HS"/health_fail "$HS"/nginx_fail \
          "$HS"/exec_fail "$HS"/tarball_fail "$HS"/pveam_download_fail \
          "$HS"/pvesm_rows "$HS"/pvesm_vztmpl_rows "$HS"/pveam_available "$HS"/nginx_active
    : > "$HS/calls.log"
}

run_installer() {
    ( unshare -rm env -i PATH="$HOSTBIN:/usr/sbin:/usr/bin:/sbin:/bin" \
        HARNESS_STATE="$HS" HOME=/root TERM=dumb LANG=C.UTF-8 \
        DAILYSTOIC_LOG_FILE="$CUR_DIR/installer.log" \
        bash "$SCRIPT" "$@" < /dev/null > "$CUR_DIR/out.log" 2>&1 )
    local ec=$?
    "$REAL_SLEEP" 0.1
    echo "$ec"
}
run_installer_env() {
    local envs="$1"; shift
    local -a ev=()
    read -r -a ev <<< "$envs"
    ( unshare -rm env -i PATH="$HOSTBIN:/usr/sbin:/usr/bin:/sbin:/bin" \
        HARNESS_STATE="$HS" HOME=/root TERM=dumb LANG=C.UTF-8 \
        DAILYSTOIC_LOG_FILE="$CUR_DIR/installer.log" "${ev[@]}" \
        bash "$SCRIPT" "$@" < /dev/null > "$CUR_DIR/out.log" 2>&1 )
    local ec=$?
    "$REAL_SLEEP" 0.1
    echo "$ec"
}
run_installer_bash_c() {
    ( unshare -rm env -i PATH="$HOSTBIN:/usr/sbin:/usr/bin:/sbin:/bin" \
        HARNESS_STATE="$HS" HOME=/root TERM=dumb LANG=C.UTF-8 \
        DAILYSTOIC_LOG_FILE="$CUR_DIR/installer.log" \
        bash -c "$(cat "$SCRIPT")" "$@" < /dev/null > "$CUR_DIR/out.log" 2>&1 )
    local ec=$?
    "$REAL_SLEEP" 0.1
    echo "$ec"
}

SITE_MOCK="$MK/opt/daily-stoic/site"
SITE_VER=$(sed -n 's/.*"version":"\([^"]*\)".*/\1/p' "$ROOT/site/data/entries.de.json" | head -n1)
NGINX_MOCK="$MK/etc/nginx/sites-available/daily-stoic"
CONF_MOCK="$MK/etc/daily-stoic.conf"
INSTALL_ARGS=(--non-interactive --id 150)

# shellcheck disable=SC2034
{
echo "════════════════════════════════════════════════════════════"
echo " 🏛️  DailyStoicServer Harness – $(date +%H:%M:%S)"
echo "════════════════════════════════════════════════════════════"

# ════════════════ A. Argumente & Validierung ════════════════
t "--help"
reset_state
ec=$(run_installer --help); assert_exit 0 "$ec"
assert_out "--update"; assert_out "--non-interactive"; assert_out "Daily Stoic"; assert_out "--force"

t "unbekannte Option"
reset_state
ec=$(run_installer --bogus); assert_exit 1 "$ec"
assert_out "Unbekannte Option"

t "--id nicht numerisch / zu klein / zu groß"
reset_state
ec=$(run_installer --id abc --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültige Container-ID"
reset_state
ec=$(run_installer --id 50 --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültige Container-ID"
reset_state
ec=$(run_installer --id 1000000000 --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültige Container-ID"

t "--id belegt (fremder CT)"
reset_state
echo "150 running admidio" >> "$HS/ct_list"
echo "running" > "$HS/ct_150.status"; echo "admidio" > "$HS/ct_150.hostname"
ec=$(run_installer --id 150 --non-interactive); assert_exit 1 "$ec"
assert_out "bereits belegt"; assert_out "admidio"

t "--port ungültig (Text, zu klein, zu groß)"
reset_state
ec=$(run_installer --port abc --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültiger Port"
reset_state
ec=$(run_installer --port 80 --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültiger Port"
reset_state
ec=$(run_installer --port 70000 --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültiger Port"

t "--cores / --memory / --disk ungültig"
reset_state
ec=$(run_installer --cores 0 --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültige CPU-Anzahl"
reset_state
ec=$(run_installer --memory 128 --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültige RAM-Größe"
reset_state
ec=$(run_installer --disk 1 --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültige Disk-Größe"

t "--hostname / --ip / --gateway ungültig"
reset_state
ec=$(run_installer --hostname Bad_Name --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültiger Hostname"
reset_state
ec=$(run_installer --ip 10.0.0.5 --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültige statische IP"
reset_state
ec=$(run_installer --ip 10.0.0.5/24 --gateway nope --non-interactive); assert_exit 1 "$ec"; assert_out "Ungültiges Gateway"

t "--debug zeigt bash-Trace"
reset_state
ec=$(run_installer --debug --port 80 --non-interactive); assert_exit 1 "$ec"
assert_out_re '^\+ msg_err'

# ════════════════ B. Frische Installation ════════════════
t "Standard-Installation (non-interactive, Defaults)"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
assert_out "erfolgreich installiert"
assert_out "http://10.120.5.42:8785/"
assert_out "CTID      : 150 (daily-stoic)"
assert_out "1 vCPU, 1024 MB RAM, 512 MB Swap, 4G Disk"
assert_out "Root-PW   :"
assert_out "-- --update --id 150"
assert_out "Storage automatisch gewählt: local ("
assert_fcontains "$HS/ct_150.create" "--hostname daily-stoic"
assert_fcontains "$HS/ct_150.create" "--unprivileged 1"
assert_fcontains "$HS/ct_150.create" "--features nesting=1,keyctl=1"
assert_fcontains "$HS/ct_150.create" "--rootfs local:4"
assert_fcontains "$HS/ct_150.create" "ip=dhcp"
assert_fcontains "$HS/ct_150.create" "debian-13-standard_13.6-1_amd64.tar.zst"
if [[ "$(cat "$HS/ct_150.onboot" 2>/dev/null)" == "1" ]]; then pass "onboot=1 nach pct set"; else fail "onboot nicht 1"; fi
assert_file "$SITE_MOCK/index.html"
assert_file "$SITE_MOCK/app.js"
assert_file "$SITE_MOCK/data/entries.de.json"
assert_file "$SITE_MOCK/data/entries.en.json"
assert_file "$SITE_MOCK/manifest.webmanifest"
assert_file "$SITE_MOCK/sw.js"
assert_file "$NGINX_MOCK"
assert_fcontains "$NGINX_MOCK" "listen 8785;"
assert_fcontains "$NGINX_MOCK" "root $SITE_MOCK;"
assert_fcontains "$NGINX_MOCK" "Content-Security-Policy"
assert_fcontains "$NGINX_MOCK" "application/manifest+json"
assert_fcontains "$CONF_MOCK" "PORT=8785"
assert_no_file "$MK/etc/nginx/sites-enabled/default"
assert_file "$MK/etc/nginx/sites-enabled/daily-stoic"
assert_fcontains "$HS/apt_packages.log" "nginx"
assert_fcontains "$HS/apt_packages.log" "curl"
assert_calls 1 "pveam update"
assert_calls 1 "pct set 150 --onboot 1"
assert_calls 1 "systemctl restart nginx"
assert_calls 1 "nginx -t"
assert_out "Storage automatisch gewählt: local ("
assert_out "Healthcheck: http://10.120.5.42:8785/health → HTTP 200 (ok)"
assert_out "Web-UI antwortet: http://10.120.5.42:8785/ → HTTP 200 (Daily Stoic)"
assert_out "Asset data/entries.de.json → HTTP 200"
assert_out "Asset sw.js → HTTP 200"
assert_fcontains "$NGINX_MOCK" "location = /health"
assert_fcontains "$NGINX_MOCK" 'return 200 "ok";' 

pw_plain=$(/bin/sed -n 's/^  Root-PW   : \([^ ]*\).*/\1/p' "$CUR_DIR/out.log" | head -n1)
if [[ -n "$pw_plain" ]]; then
    if /bin/grep -qF -- "$pw_plain" "$CUR_DIR/installer.log" 2>/dev/null; then
        fail "Root-PW steht im Installer-Log"
    else
        pass "Root-PW nicht im Installer-Log"
    fi
    if /bin/grep -qF "(nicht protokolliert" "$CUR_DIR/installer.log" 2>/dev/null; then
        pass "Log enthält redigierte Root-PW-Zeile"
    else
        fail "redigierte Root-PW-Zeile fehlt im Log"
    fi
else
    fail "Root-PW nicht in der Ausgabe gefunden"
fi

t "Template-Wahl: arm64-Host filtert amd64-Templates heraus"
reset_state
echo arm64 > "$HS/arch"
touch "$HS/templates/debian-13-standard_13.6-1_arm64.tar.zst"
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
assert_fcontains "$HS/ct_150.create" "debian-13-standard_13.6-1_arm64.tar.zst"
assert_no_calls "amd64.tar.zst"

t "Template-Wahl: nur Debian 12 verfügbar → Fallback 12"
reset_state
rm -f "$HS/templates/debian-13-standard_13.6-1_amd64.tar.zst"
printf 'system debian-12-standard_12.12-1_amd64.tar.zst\nsystem alpine-3.22-default_3.22.0_amd64.tar.xz\n' > "$HS/pveam_available"
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
assert_fcontains "$HS/ct_150.create" "debian-12-standard_12.12-1_amd64.tar.zst"
assert_out "Template vorhanden"

t "Template-Download: fehlt lokal → pveam download, Vol-ID aus pveam list"
reset_state
rm -f "$HS/templates/debian-13-standard_13.6-1_amd64.tar.zst"
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
assert_calls 1 "pveam download local debian-13-standard_13.6-1_amd64.tar.zst"
assert_fcontains "$HS/ct_150.create" "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"

t "Storage-Parsing: PVE-9-KiB, inaktive/fast volle Thin-Pools, Bytes-Format"
reset_state
cat > "$HS/pvesm_rows" <<'ROWS'
Name            Type      Status     Total (KiB)      Used (KiB) Available (KiB)        %
local            dir      active        71126168        57067412        14058756   80.23%
local-lvm    lvmthin      active       165195776       150000000        15195776   90.00%
data         zfspool      active        80000000        78000000         2000000    2.50%
ROWS
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
assert_out "Storage automatisch gewählt: local ("
assert_no_calls "--rootfs data:"

t "Storage-Parsing: Bytes-Format (PVE 8), Thin-Pool mit genug Reserve"
reset_state
cat > "$HS/pvesm_rows" <<'ROWS'
Name       Type      Status     Total          Used          Available      %
local      dir       active   71126168       57067412        14058756   80.23
fast     lvmthin     active  165195776000   100000000000    65195776000   60.00
ROWS
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
assert_out "Storage automatisch gewählt: fast (Thin-Pool"

t "Storage: explizit ungültig → Fehler; kein Storage frei → Abbruch"
reset_state
ec=$(run_installer --storage gibtsnicht --non-interactive); assert_exit 1 "$ec"
assert_out "existiert nicht"; assert_no_calls "pct create"
reset_state
cat > "$HS/pvesm_rows" <<'ROWS'
Name       Type      Status     Total (KiB)   Used (KiB) Available (KiB)   %
local      dir       active        5000000      4999000          1000  99.9%
tiny     lvmthin     active        5000000      4000000       1000000  80.0%
ROWS
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 1 "$ec"
assert_out "Kein Storage hat genug freien Platz"; assert_no_calls "pct create"

t "CT-ID: Default nextid überspringt belegte CTs und VMs"
reset_state
echo 125 > "$HS/nextid"
echo "125 running alt" >> "$HS/ct_list"; echo "running" > "$HS/ct_125.status"; echo "alt" > "$HS/ct_125.hostname"
echo "     126 altvm                stopped             1024      8" >> "$HS/qm_list"
ec=$(run_installer --non-interactive); assert_exit 0 "$ec"
assert_out "CTID      : 127 (daily-stoic)"
assert_fcontains "$HS/ct_127.create" "--hostname daily-stoic"

t "Statische IP + Gateway + eigener Port/Hostname/Ressourcen"
reset_state
ec=$(run_installer --non-interactive --id 150 --ip 10.20.30.40/24 --gateway 10.20.30.1 \
    --port 9001 --hostname stoic-buch --cores 2 --memory 1024 --disk 8); assert_exit 0 "$ec"
assert_fcontains "$HS/ct_150.create" "ip=10.20.30.40/24,gw=10.20.30.1"
assert_out "http://10.120.5.42:9001/"
assert_out "CTID      : 150 (stoic-buch)"
assert_out "2 vCPU, 1024 MB RAM, 512 MB Swap, 8G Disk"
assert_fcontains "$NGINX_MOCK" "listen 9001;"
assert_fcontains "$CONF_MOCK" "PORT=9001"

t "Einzeiler-Form: bash -c \"…\" --id 150  (\$0='--id')"
reset_state
ec=$(run_installer_bash_c --id 150 --non-interactive); assert_exit 0 "$ec"
assert_out "erfolgreich installiert"
assert_out "CTID      : 150 (daily-stoic)"

t "Einzeiler-Form: bash -c \"…\" -- --non-interactive --id 150"
reset_state
ec=$(run_installer_bash_c -- --non-interactive --id 150); assert_exit 0 "$ec"
assert_out "erfolgreich installiert"

t "Einzeiler-Form: Copy-Paste-Anführungszeichen toleriert"
reset_state
ec=$(run_installer_bash_c '"' --non-interactive --id 150); assert_exit 0 "$ec"
assert_out "erfolgreich installiert"

t "Umgebungsvariablen (CTID/PORT/RAM/CORES/DISK)"
reset_state
ec=$(run_installer_env "CTID=155 PORT=8790 RAM=768 CORES=2 DISK=6" --non-interactive); assert_exit 0 "$ec"
assert_out "CTID      : 155 (daily-stoic)"
assert_out "http://10.120.5.42:8790/"
assert_out "2 vCPU, 768 MB RAM, 512 MB Swap, 6G Disk"

t "Idempotenz: erneuter Lauf auf eigenem CT → Update statt Neuanlage"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
calls_before=$(/bin/grep -c "pct create" "$HS/calls.log" || true)
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
assert_out "existiert bereits"
assert_out "Update abgeschlossen"
assert_out "erfolgreich installiert"
calls_after=$(/bin/grep -c "pct create" "$HS/calls.log" || true)
if [[ "$calls_before" == "$calls_after" ]]; then pass "kein zweites pct create"; else fail "pct create erneut aufgerufen"; fi
assert_file "$SITE_MOCK/data/entries.de.json"

t "--force: eigener CT wird gelöscht und frisch neu angelegt (mit --yes)"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
: > "$HS/calls.log"
ec=$(run_installer --force --yes --id 150 --non-interactive); assert_exit 0 "$ec"
assert_out "gelöscht (--force)"
assert_out "erfolgreich installiert"
assert_calls 1 "pct stop 150"
assert_calls 1 "pct destroy 150 --purge"
assert_calls 1 "pct create 150"
assert_file "$SITE_MOCK/index.html"
assert_fcontains "$NGINX_MOCK" "location = /health"

t "--force: nicht-interaktiv ohne --yes verweigert das Löschen"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
ec=$(run_installer --force --id 150 --non-interactive); assert_nonzero "$ec"
assert_out "zusätzlich --yes angeben"
assert_no_calls "pct destroy 150"
assert_file "$HS/ct_150.status"

t "--force: fremder CT am Ziel wird nicht gelöscht"
reset_state
echo "150 running fremd" >> "$HS/ct_list"
echo "running" > "$HS/ct_150.status"; echo "fremd" > "$HS/ct_150.hostname"
ec=$(run_installer --force --yes --id 150 --non-interactive); assert_nonzero "$ec"
assert_out "--force löscht nur eigene Container"
assert_no_calls "pct destroy"
assert_file "$HS/ct_150.status"

t "--force: ohne --id findet und ersetzt den eigenen Container per Hostname"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
ec=$(run_installer --force --yes --non-interactive); assert_exit 0 "$ec"
assert_out "CTID      : 150 (daily-stoic)"
assert_calls 1 "pct destroy 150 --purge"
assert_calls 1 "pct create 150"

# ════════════════ C. Update ════════════════
t "--update: Site neu laden, nginx neu starten, Konfiguration erhalten"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
printf 'CUSTOM=1\n' >> "$CONF_MOCK" 2>/dev/null || true
: > "$HS/restarts.log"
ec=$(run_installer --update --id 150); assert_exit 0 "$ec"
assert_out "Aktualisiere Daily Stoic"
assert_out "Update abgeschlossen"
assert_out "erfolgreich installiert"
assert_calls 1 "restart nginx"
assert_fcontains "$CONF_MOCK" "PORT=8785"
assert_fcontains "$NGINX_MOCK" "listen 8785;"
assert_file "$SITE_MOCK/sw.js"

t "--update: gestoppter CT wird gestartet; Hostname-Suche ohne --id"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
pct_mock_status="$HS/ct_150.status"; echo "stopped" > "$pct_mock_status"
/bin/sed -i 's|^150 .*|150 stopped daily-stoic|' "$HS/ct_list"
: > "$HS/calls.log"
ec=$(run_installer --update); assert_exit 0 "$ec"
assert_out "Starte Container 150"
assert_out "Update abgeschlossen"
assert_calls 1 "pct start 150"
assert_calls 2 "pct exec 150"

t "--update mit neuem --port schreibt nginx-Config um"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
ec=$(run_installer --update --id 150 --port 8899); assert_exit 0 "$ec"
assert_fcontains "$NGINX_MOCK" "listen 8899;"
assert_fcontains "$CONF_MOCK" "PORT=8899"

t "--update/--status/--uninstall mit fremdem CT unter --id → Abbruch ohne Änderung"
reset_state
echo "150 running openworkspace" >> "$HS/ct_list"
echo "running" > "$HS/ct_150.status"; echo "openworkspace" > "$HS/ct_150.hostname"
ec=$(run_installer --update --id 150); assert_nonzero "$ec"
assert_out "gehört zu 'openworkspace', nicht zu Daily Stoic"
assert_no_calls "pct exec 150"
ec=$(run_installer --status --id 150); assert_nonzero "$ec"
assert_out "gehört zu 'openworkspace'"
ec=$(run_installer --uninstall --id 150 --yes); assert_nonzero "$ec"
assert_out "gehört zu 'openworkspace'"
assert_no_calls "pct destroy"
assert_no_calls "restart nginx"

t "--update: kein Container vorhanden → klare Fehlermeldung"
reset_state
ec=$(run_installer --update); assert_nonzero "$ec"
assert_out "Keine Daily Stoic-Installation gefunden"

# ════════════════ D. Status & Uninstall ════════════════
t "--status: laufende Instanz → Exit 0, Werte"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
ec=$(run_installer --status --id 150); assert_exit 0 "$ec"
assert_out "Daily Stoic – Status"
assert_out "Zustand   : running"
assert_out "onboot    : 1"
assert_out "Service   : active (nginx)"
assert_out "HTTP /    : 200"
assert_out "Health    : 200"
assert_out "http://10.120.5.42:8785/"
assert_out "Version   : ${SITE_VER}"

t "--status: gestoppter CT → Exit 0 mit Hinweis"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
echo "stopped" > "$HS/ct_150.status"
/bin/sed -i 's|^150 .*|150 stopped daily-stoic|' "$HS/ct_list"
ec=$(run_installer --status --id 150); assert_exit 0 "$ec"
assert_out "Container gestoppt"

t "--status: Dienst/HTTP kaputt → Exit 1"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
rm -f "$HS/nginx_active"
ec=$(run_installer --status --id 150); assert_exit 1 "$ec"
assert_out "Service   : inactive"

t "--uninstall ohne --yes (non-interactive) → verweigert"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
ec=$(run_installer --uninstall --id 150 --non-interactive); assert_nonzero "$ec"
assert_out "--yes"
assert_file "$HS/ct_150.status"

t "--uninstall --yes: CT stoppen, löschen, purgen"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
ec=$(run_installer --uninstall --id 150 --yes); assert_exit 0 "$ec"
assert_out "gelöscht"
assert_no_file "$HS/ct_150.status"
assert_calls 1 "pct stop 150"
assert_calls 1 "pct destroy 150 --purge"

# ════════════════ E. Fehlerkette & Robustheit ════════════════
t "Tarball-Download schlägt fehl → ERR-Trap mit Phase/Zeile/Exit"
reset_state
touch "$HS/tarball_fail"
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_nonzero "$ec"
assert_out "==================== FEHLER ===================="
assert_out "Exit-Code :"
assert_out "Zeile     :"
assert_out "Phase     :"
assert_out "CTID      : 150"
assert_out "Download fehlgeschlagen"
assert_out "Für den vollständigen bash-Trace"

t "nginx -t schlägt fehl → Fehlerkette + Diagnose"
reset_state
touch "$HS/nginx_fail"
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_nonzero "$ec"
assert_out "FEHLER"
assert_out "Phase     : nginx-Konfiguration"
assert_out "nginx -t"
assert_out "nginx: configuration file test failed"

t "Verifikation: HTTP 000 → Exit ≠0 mit Asset-Diagnose"
reset_state
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 0 "$ec"
# Health-Flag setzen und Update erzwingen → verify schlägt fehl
touch "$HS/health_fail"
ec=$(run_installer --update --id 150); assert_nonzero "$ec"
assert_out "Web-UI antwortet nicht korrekt"
assert_out "Asset data/entries.de.json → HTTP 000"
assert_out "---- Diagnose ----"

t "Template fehlt komplett → sauberer Abbruch vor pct create"
reset_state
rm -f "$HS/templates/"*
: > "$HS/pveam_available"
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_exit 1 "$ec"
assert_out "Kein Debian-Template"; assert_no_calls "pct create"

t "pct create schlägt fehl → ERR-Trap, kein Summary"
reset_state
touch "$HS/create_fail"
ec=$(run_installer "${INSTALL_ARGS[@]}"); assert_nonzero "$ec"
assert_out "FEHLER"; assert_out "Phase     : Container-Erstellung"
assert_no_out "erfolgreich installiert"

t "Nicht als root → klare Meldung"
reset_state
ec=$( ( env -i PATH="$HOSTBIN:/usr/bin:/bin" HARNESS_STATE="$HS" HOME=/root \
    bash "$SCRIPT" --non-interactive > "$CUR_DIR/out.log" 2>&1 ); echo $? )
assert_exit 1 "$ec"
assert_out "Bitte als root ausführen"

t "nginx-Konfigurationsdatei im Repo deckt sich mit Installer-Template"
if [[ -f "$NGINX_SOURCE" ]]; then
    pass "deploy/dailystoic.nginx.conf vorhanden"
    if /bin/grep -q 'listen 8785;' "$NGINX_SOURCE" && /bin/grep -q 'application/manifest+json' "$NGINX_SOURCE" \
       && /bin/grep -q 'Content-Security-Policy' "$NGINX_SOURCE" && /bin/grep -q 'location = /health' "$NGINX_SOURCE"; then
        pass "Repo-Konfiguration enthält Port, Manifest-Typ, Health und CSP"
    else
        fail "Repo-Konfiguration unvollständig"
    fi
else
    fail "deploy/dailystoic.nginx.conf fehlt"
fi

echo "════════════════════════════════════════════════════════════"
echo " Ergebnis: $PASSED bestanden, $FAILED fehlgeschlagen ($CASE_N Cases)"
echo "════════════════════════════════════════════════════════════"
}
if [[ "$FAILED" -gt 0 ]]; then exit 1; fi
exit 0
