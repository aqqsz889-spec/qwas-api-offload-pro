#!/usr/bin/env bash
# apirun — run Claude API calls through the official `ant` CLI (billed to your Console/API account).
# Works on: Windows (Git Bash), WSL, macOS, Linux, and cloud sandboxes (claude.ai chat / mobile / cloud sessions).
#
# Commands:
#   apirun.sh doctor                     Detect environment; print ant / auth / network / python status
#   apirun.sh install                    Download official ant for this OS (checksum-verified) into ~/.local/bin
#   apirun.sh login                      Browser login on THIS machine (local desktop / terminal)
#   apirun.sh login-start                Remote login step 1: print an authorize URL (no browser here)
#   apirun.sh login-finish <CODE>        Remote login step 2: submit the code shown after authorizing
#   apirun.sh logout                     Revoke and delete stored credentials
#   apirun.sh run -i prompt.md -o result.md [-m model] [-t max_tokens] [-s system.md] [-f file]... [-j job] [-r role] [-e effort]
#                                        effort = low|medium|high|max (thinking depth; low = cheapest, no extended thinking)
#                                        role = solo|planner|executor|reviewer (for per-role cost); system prompt is cached
#   apirun.sh selftest                   Tiny Haiku request to prove everything works
#   apirun.sh usage [job]                Totals (calls, tokens, USD) per model and role; optional job filter
#   apirun.sh cost                       Today's spend in USD (checked against APIRUN_BUDGET_USD)
#
# Env: APIRUN_ANT (ant path), APIRUN_ANT_VERSION (pin version), APIRUN_ANT_FLAGS (extra ant flags, e.g. --profile x),
#      APIRUN_HOME (log dir, default ~/.api-offload), APIRUN_BUDGET_USD (daily spend cap; run refuses with exit 9 once reached)
#
# Exit codes: 0 ok | 1 other | 2 not logged in / auth | 3 billing | 4 network | 5 output truncated (result written)
#             6 bad arguments | 7 login session expired | 8 ant not installed | 9 daily budget reached
set -u

DEFAULT_ANT_VERSION="2.21.0"
REPO="https://github.com/anthropics/anthropic-cli"
LOGDIR="${APIRUN_HOME:-$HOME/.api-offload}"; mkdir -p "$LOGDIR"
USAGE_CSV="$LOGDIR/usage.csv"
# USD per million tokens: input, output (cache read = 0.1x input, cache write = 1.25x input)
PRICES_PY='P={"opus":(4,20),"sonnet":(2,10),"haiku":(0.1,0.5),"fable":(10,50),"mythos":(10,50)}
def price(m):
    for k,v in P.items():
        if k in m: return v
    return (4,20)
def cost(m,i,o,cr=0,cw=0):
    a,b=price(m); return (i*a+o*b+cr*a*0.1+cw*a*1.25)/1e6
HDR="time,job,role,model,input_tokens,output_tokens,cache_read,cache_write,usd,stop_reason"
def load(path):
    import csv,os
    if not os.path.exists(path): return []
    rows=list(csv.DictReader(open(path,encoding="utf-8")))
    for r in rows:
        r.setdefault("role","solo"); r.setdefault("cache_read","0"); r.setdefault("cache_write","0")
        if not r.get("usd"): r["usd"]=str(round(cost(r["model"],int(r["input_tokens"] or 0),int(r["output_tokens"] or 0)),6))
    return rows
'

# ---------- platform ----------
case "$(uname -s)" in
  Linux*)  if grep -qi microsoft /proc/version 2>/dev/null; then PLATFORM=wsl; else PLATFORM=linux; fi;;
  Darwin*) PLATFORM=macos;;
  MINGW*|MSYS*|CYGWIN*) PLATFORM=windows;;
  *) PLATFORM=unknown;;
esac
case "$(uname -m)" in x86_64|amd64) ARCH=amd64;; aarch64|arm64) ARCH=arm64;; i?86) ARCH=386;; *) ARCH="$(uname -m)";; esac
EXE=""; [ "$PLATFORM" = windows ] && EXE=".exe"
BIN_DIR="$HOME/.local/bin"

find_ant() {
  if [ -n "${APIRUN_ANT:-}" ] && [ -x "$APIRUN_ANT" ]; then echo "$APIRUN_ANT"; return; fi
  if [ -x "$BIN_DIR/ant$EXE" ]; then echo "$BIN_DIR/ant$EXE"; return; fi
  command -v ant 2>/dev/null && return
  return 1
}
ANT="$(find_ant || true)"

# Path as the ant/python binaries see it (Windows native tools need C:/... not /c/...)
native() { local p; p="$(cd "$(dirname -- "$1")" 2>/dev/null && pwd)/$(basename -- "$1")"
  if [ "$PLATFORM" = windows ] && command -v cygpath >/dev/null; then cygpath -m "$p"; else echo "$p"; fi; }

PY=()
for c in python3 python "py -3"; do
  if $c -c "import json,sys" >/dev/null 2>&1; then read -r -a PY <<< "$c"; break; fi
done

need_ant() { [ -n "$ANT" ] || { echo "ERR_NOT_INSTALLED: ant not found. Run: apirun.sh install" >&2; exit 8; }; }

auth_ok() {
  [ -n "${ANTHROPIC_API_KEY:-}${ANTHROPIC_AUTH_TOKEN:-}" ] && return 0
  [ -n "$ANT" ] || return 1
  ! "$ANT" auth status 2>&1 | grep -qi "not configured"
}

yq() { local s="$1"; s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; printf '"%s"' "$s"; }

sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }

classify_err() { # $1 = stderr file; prints message, returns code
  local e; e="$(tr '[:upper:]' '[:lower:]' < "$1")"
  if   echo "$e" | grep -qE "aren't logged in|401|403|unauthori|authenticat|invalid.*token|token.*expired|invalid_grant"; then
       echo "ERR_AUTH: not logged in or login expired. Log in again (apirun.sh login / login-start)." >&2; return 2
  elif echo "$e" | grep -qE 'credit|billing|balance|402|payment'; then
       echo "ERR_BILLING: API credit balance too low. Top up at https://platform.claude.com (Billing)." >&2; return 3
  elif echo "$e" | grep -qE 'resolve|timed? ?out|connection|network|dial tcp|no such host|eof|tls|proxy'; then
       echo "ERR_NETWORK: cannot reach the Claude API (proxy / firewall / WSL networking)." >&2; return 4
  else echo "ERR_OTHER: call failed (raw error above)." >&2; return 1; fi
}

cmd="${1:-help}"; shift || true
case "$cmd" in

doctor)
  echo "PLATFORM=$PLATFORM ARCH=$ARCH"
  if [ -n "$ANT" ]; then echo "ANT=$ANT"; echo "ANT_VERSION=$("$ANT" --version 2>/dev/null | awk '{print $NF}')"; else echo "ANT=missing"; fi
  if auth_ok; then echo "AUTH=ok"; else echo "AUTH=none"; fi
  [ ${#PY[@]} -gt 0 ] && echo "PYTHON=${PY[*]}" || echo "PYTHON=missing (usage stats disabled, still works)"
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 https://api.anthropic.com/v1/messages 2>/dev/null)
  case "$code" in 401|403|404|405) echo "NET=ok";; *) echo "NET=fail (http=$code)";; esac
  if [ -d /mnt/user-data ] || [ -n "${CLAUDE_CODE_REMOTE:-}" ]; then echo "SURFACE_HINT=cloud"; fi
  case "$PLATFORM" in
    windows|macos) echo "LOGIN_MODE=browser";;
    linux) if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && [ ! -d /mnt/user-data ]; then echo "LOGIN_MODE=browser"; else echo "LOGIN_MODE=code"; fi;;
    *) echo "LOGIN_MODE=code";;
  esac
  ;;

install)
  V="${APIRUN_ANT_VERSION:-}"
  if [ -z "$V" ]; then
    loc=$(curl -sI --max-time 15 "$REPO/releases/latest" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="location:"{print $2}' | tail -1)
    V="${loc##*/v}"; [[ "$V" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || V="$DEFAULT_ANT_VERSION"
  fi
  case "$PLATFORM" in
    linux|wsl) A="ant_${V}_linux_${ARCH}.tar.gz";;
    macos)     A="ant_${V}_macos_${ARCH}.zip";;
    windows)   A="ant_${V}_windows_${ARCH}.zip";;
    *) echo "ERR: unsupported platform $(uname -s)" >&2; exit 1;;
  esac
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  echo "Downloading $A ..."
  curl -fsSL --max-time 300 -o "$T/$A" "$REPO/releases/download/v$V/$A" || { echo "ERR_NETWORK: download failed" >&2; exit 4; }
  curl -fsSL --max-time 60 -o "$T/sums" "$REPO/releases/download/v$V/ant_${V}_checksums.txt" || { echo "ERR_NETWORK: checksum download failed" >&2; exit 4; }
  want=$(awk -v f="$A" '$2==f{print $1}' "$T/sums"); got=$(sha256 "$T/$A")
  [ -n "$want" ] && [ "$want" = "$got" ] || { echo "ERR: checksum mismatch — not installing" >&2; exit 1; }
  echo "Checksum OK"
  mkdir -p "$T/x" "$BIN_DIR"
  case "$A" in
    *.tar.gz) tar -xzf "$T/$A" -C "$T/x";;
    *.zip) if command -v unzip >/dev/null; then unzip -q "$T/$A" -d "$T/x"
           elif [ ${#PY[@]} -gt 0 ]; then "${PY[@]}" -c "import zipfile,sys;zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$(native "$T/$A")" "$(native "$T/x")"
           else powershell.exe -NoProfile -Command "Expand-Archive -Force '$(native "$T/$A")' '$(native "$T/x")'"; fi;;
  esac
  f=$(find "$T/x" -type f -name "ant$EXE" | head -1); [ -n "$f" ] || { echo "ERR: ant binary not found in archive" >&2; exit 1; }
  cp "$f" "$BIN_DIR/ant$EXE" && chmod +x "$BIN_DIR/ant$EXE"
  "$BIN_DIR/ant$EXE" --version || exit 1
  echo "Installed to $BIN_DIR/ant$EXE"
  ;;

login)
  need_ant
  "$ANT" auth login --timeout 10m; rc=$?
  auth_ok && { echo "LOGIN OK"; exit 0; }; exit $([ $rc -eq 0 ] && echo 2 || echo $rc)
  ;;

login-start)
  need_ant
  [ "$PLATFORM" = windows ] && { echo "ERR: on Windows use: apirun.sh login (browser opens automatically)" >&2; exit 6; }
  L="$LOGDIR/login"; mkdir -p "$L"
  [ -f "$L/pid" ] && kill "$(cat "$L/pid")" 2>/dev/null
  rm -f "$L/fifo" "$L/log"; mkfifo "$L/fifo"
  nohup bash -c 'exec 3<>"$1"; exec "$2" auth login --no-browser --timeout 15m <&3' _ "$L/fifo" "$ANT" > "$L/log" 2>&1 &
  echo $! > "$L/pid"
  for _ in $(seq 1 30); do grep -q "oauth/authorize" "$L/log" 2>/dev/null && break; sleep 0.5; done
  url=$(grep -oE 'https://[^ ]*oauth/authorize[^ ]*' "$L/log" | head -1)
  [ -n "$url" ] || { cat "$L/log" >&2; echo "ERR: could not get authorize URL" >&2; exit 1; }
  echo "AUTHORIZE_URL=$url"
  echo "Open the URL, sign in to the Claude Console, authorize, then send back the code shown on the page (valid ~15 min)."
  ;;

login-finish)
  need_ant
  code="${1:-}"; [ -n "$code" ] || { echo "ERR: usage: apirun.sh login-finish <CODE>" >&2; exit 6; }
  L="$LOGDIR/login"
  if [ ! -f "$L/pid" ] || ! kill -0 "$(cat "$L/pid")" 2>/dev/null; then
    echo "ERR_LOGIN_EXPIRED: the login session ended. Run login-start again for a new URL." >&2; exit 7
  fi
  printf '%s\n' "$code" > "$L/fifo"
  for _ in $(seq 1 60); do kill -0 "$(cat "$L/pid")" 2>/dev/null || break; sleep 0.5; done
  rm -f "$L/fifo" "$L/pid"
  if auth_ok; then rm -f "$L/log"; echo "LOGIN OK"; exit 0; fi
  sed -n '/Code:/,$p' "$L/log" >&2; rm -f "$L/log"
  echo "ERR_AUTH: login failed (code wrong/expired?). Run login-start again." >&2; exit 2
  ;;

logout)
  need_ant; "$ANT" auth logout && echo "LOGGED OUT"
  ;;

run)
  need_ant
  MODEL="claude-sonnet-5-5"; MAXTOK=4096; IN=""; OUT=""; SYS=""; JOB="job"; ROLE="solo"; EFFORT=""; FILES=()
  while getopts "i:o:m:t:s:f:j:r:e:" opt; do
    case $opt in i) IN="$OPTARG";; o) OUT="$OPTARG";; m) MODEL="$OPTARG";; t) MAXTOK="$OPTARG";;
      s) SYS="$OPTARG";; f) FILES+=("$OPTARG");; j) JOB="$OPTARG";; r) ROLE="$OPTARG";; e) EFFORT="$OPTARG";; *) exit 6;; esac
  done
  if [ -n "${APIRUN_BUDGET_USD:-}" ] && [ ${#PY[@]} -gt 0 ]; then
    spent=$("${PY[@]}" -c "$PRICES_PY
import sys,datetime; t=datetime.date.today().isoformat()
print(round(sum(float(r['usd']) for r in load(sys.argv[1]) if r['time'].startswith(t)),4))" "$(native "$USAGE_CSV")")
    if "${PY[@]}" -c "import sys; sys.exit(0 if float(sys.argv[1])>=float(sys.argv[2]) else 1)" "$spent" "$APIRUN_BUDGET_USD"; then
      echo "ERR_BUDGET: today's spend \$$spent has reached APIRUN_BUDGET_USD=\$$APIRUN_BUDGET_USD" >&2; exit 9
    fi
  fi
  [ -n "$IN" ] && [ -n "$OUT" ] || { echo "ERR: run needs -i <prompt file> and -o <output file>" >&2; exit 6; }
  [ -f "$IN" ] || { echo "ERR: prompt file not found: $IN" >&2; exit 6; }
  [ -z "$SYS" ] || [ -f "$SYS" ] || { echo "ERR: system file not found: $SYS" >&2; exit 6; }
  auth_ok || { echo "ERR_AUTH: not logged in. Run apirun.sh login (local) or login-start (remote)." >&2; exit 2; }
  mkdir -p "$(dirname -- "$OUT")"
  W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
  {
    echo "model: $MODEL"; echo "max_tokens: $MAXTOK"
    [ -n "$EFFORT" ] && echo "output_config: {effort: $EFFORT}"
    if [ -n "$SYS" ]; then
      echo "system:"; echo "  - type: text"; echo "    text: $(yq "@file://$(native "$SYS")")"
      echo "    cache_control: {type: ephemeral}"
    fi
    echo "messages:"; echo "  - role: user"; echo "    content:"
    for f in ${FILES[@]+"${FILES[@]}"}; do
      [ -f "$f" ] || { echo "ERR: attachment not found: $f" >&2; exit 6; }
      p=$(native "$f"); ext="${f##*.}"; ext="$(echo "$ext" | tr '[:upper:]' '[:lower:]')"
      case "$ext" in
        png) mt=image/png;; jpg|jpeg) mt=image/jpeg;; webp) mt=image/webp;; gif) mt=image/gif;; pdf) mt=application/pdf;; *) mt="";;
      esac
      if [ "$mt" = application/pdf ]; then
        echo "      - type: document"; echo "        source: {type: base64, media_type: $mt, data: $(yq "@$p")}"
      elif [ -n "$mt" ]; then
        echo "      - type: image";    echo "        source: {type: base64, media_type: $mt, data: $(yq "@$p")}"
      else
        echo "      - type: text";     echo "        text: $(yq "@file://$p")"
      fi
    done
    echo "      - type: text"; echo "        text: $(yq "@$(native "$IN")")"
  } > "$W/body.yaml" || exit 6

  attempt=0
  while :; do
    attempt=$((attempt+1))
    if [ ${#PY[@]} -gt 0 ]; then "$ANT" ${APIRUN_ANT_FLAGS:-} messages create --format json < "$W/body.yaml" > "$W/resp.json" 2> "$W/err"
    else "$ANT" ${APIRUN_ANT_FLAGS:-} messages create --transform 'content.0.text' -r < "$W/body.yaml" > "$OUT" 2> "$W/err"; fi
    rc=$?; [ $rc -eq 0 ] && break
    if grep -qiE '429|529|overloaded|rate.?limit' "$W/err" && [ $attempt -le 3 ]; then
      echo "WARN: rate limited / overloaded, retrying in $((attempt*15))s ($attempt/3)" >&2; sleep $((attempt*15)); continue
    fi
    cat "$W/err" >&2; classify_err "$W/err"; exit $?
  done

  if [ ${#PY[@]} -eq 0 ]; then echo "OK model=$MODEL (no python: usage not recorded) -> $OUT"; exit 0; fi
  "${PY[@]}" - "$(native "$W/resp.json")" "$(native "$OUT")" "$(native "$USAGE_CSV")" "$JOB" "$MODEL" "$ROLE" <<PY
$PRICES_PY
import json, sys, datetime, os
resp, out, csvp, job, model, role = sys.argv[1:7]
d = json.load(open(resp, encoding="utf-8"))
text = "\\n".join(b.get("text", "") for b in d.get("content", []) if b.get("type") == "text")
open(out, "w", encoding="utf-8").write(text)
u = d.get("usage") or {}
i, o = u.get("input_tokens", 0) or 0, u.get("output_tokens", 0) or 0
cr, cw = u.get("cache_read_input_tokens", 0) or 0, u.get("cache_creation_input_tokens", 0) or 0
sr, m = d.get("stop_reason", ""), d.get("model", model)
th = (u.get("output_tokens_details") or {}).get("thinking_tokens", 0) or 0
usd = cost(m, i, o, cr, cw)
rows = load(csvp)
need_rewrite = os.path.exists(csvp) and open(csvp, encoding="utf-8").readline().strip() != HDR
if need_rewrite:
    with open(csvp, "w", encoding="utf-8") as f:
        f.write(HDR + "\\n")
        for r in rows: f.write(",".join(str(r.get(k, "")) for k in HDR.split(",")) + "\\n")
new = not os.path.exists(csvp)
with open(csvp, "a", encoding="utf-8") as f:
    if new: f.write(HDR + "\\n")
    f.write(f"{datetime.datetime.now().isoformat(timespec='seconds')},{job},{role},{m},{i},{o},{cr},{cw},{usd:.6f},{sr}\\n")
print(f"OK model={m} role={role} input_tokens={i} output_tokens={o} (thinking {th}) cache_read={cr} cache_write={cw} usd={usd:.4f} stop_reason={sr} -> {out}")
sys.exit(5 if sr == "max_tokens" else 0)
PY
  ;;

selftest)
  T=$(mktemp -d); echo "Reply with exactly: OK" > "$T/p.md"
  bash "$0" run -i "$T/p.md" -o "$T/r.md" -m claude-haiku-5-5 -t 16 -j selftest; rc=$?
  [ $rc -eq 0 ] && echo "REPLY=$(cat "$T/r.md")" && echo "SELFTEST OK"
  rm -rf "$T"; exit $rc
  ;;

usage)
  [ -f "$USAGE_CSV" ] || { echo "No usage recorded yet."; exit 0; }
  [ ${#PY[@]} -gt 0 ] || { cat "$USAGE_CSV"; exit 0; }
  "${PY[@]}" - "$(native "$USAGE_CSV")" "${1:-}" <<PY
$PRICES_PY
import sys, collections
rows = load(sys.argv[1]); job = sys.argv[2]
if job: rows = [r for r in rows if r["job"] == job]
for key, title in (("model", "by model"), ("role", "by role")):
    agg = collections.defaultdict(lambda: [0, 0, 0, 0.0])
    for r in rows:
        a = agg[r[key]]; a[0] += 1; a[1] += int(r["input_tokens"] or 0); a[2] += int(r["output_tokens"] or 0); a[3] += float(r["usd"])
    print(f"[{title}]")
    for k, (n, i, o, c) in sorted(agg.items()):
        print(f"  {k}: {n} calls, input {i}, output {o} tokens, USD {c:.4f}")
tot = sum(float(r["usd"]) for r in rows)
print(f"total {len(rows)} calls, USD {tot:.4f}" + (f" (job {job})" if job else ""))
PY
  ;;

cost)
  [ ${#PY[@]} -gt 0 ] || { echo "python needed"; exit 1; }
  "${PY[@]}" - "$(native "$USAGE_CSV")" <<PY
$PRICES_PY
import sys, datetime
t = datetime.date.today().isoformat()
c = sum(float(r["usd"]) for r in load(sys.argv[1]) if r["time"].startswith(t))
print(f"TODAY_USD={c:.4f} BUDGET_USD=${APIRUN_BUDGET_USD:-none}")
PY
  ;;

*) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//';;
esac
