#!/usr/bin/env bash
# =============================================================================
#  fortnite-fix — repair Fortnite on Linux (Heroic + legendary)
# =============================================================================
#  Why this exists: interrupted Fortnite updates leave corrupt pak files
#  (e.g. pakchunk11-WindowsClient.ucas) and stray *.o.ucas / *.o.utoc
#  leftovers behind. Typical symptom: Battle Royale works, Save the World
#  crashes on launch.
#
#  What it does:
#    1. makes sure the game and legendary are not running
#    2. removes stray *.o.ucas / *.o.utoc files from the broken update
#    3. verifies integrity with legendary and re-downloads ONLY the corrupt
#       chunks (no 100+ GB reinstall)
#    4. writes everything to a log
#
#  Usage:
#    fortnite-fix                # repair
#    fortnite-fix --dry-run      # show what would be done, change nothing
#    fortnite-fix --deep         # also clear crash dumps and temp files
#    fortnite-fix --no-clean     # skip removal of *.o.* leftovers
#    fortnite-fix --no-verify    # only clean leftovers, no integrity check
#    fortnite-fix --all          # verify DLCs too (STW, LEGO, UEFN)
# =============================================================================

set -uo pipefail

APP="${FORTNITE_APP:-Fortnite}"
CFG="${LEGENDARY_CONFIG_PATH:-$HOME/.config/heroic/legendaryConfig/legendary}"
INSTALLED="$CFG/installed.json"
BUNDLED_LEG="/usr/lib/heroic-games-launcher/app.asar.unpacked/build/bin/x64/linux/legendary"
MIN_FREE_GB="${MIN_FREE_GB:-5}"

DRY=0
DEEP=0
CLEAN=1
VERIFY=1
ALL=0

usage() {
  cat <<'EOF'
fortnite-fix — repair Fortnite on Linux (Heroic + legendary)

Usage:
  fortnite-fix                repair: clean leftovers + verify/repair files
  fortnite-fix --dry-run      show what would be done, change nothing
  fortnite-fix --deep         also clear crash dumps and legendary temp files
  fortnite-fix --no-clean     skip removal of *.o.ucas / *.o.utoc leftovers
  fortnite-fix --no-verify    only clean leftovers, no integrity check
  fortnite-fix --all          verify DLCs too (STW, LEGO, UEFN)
  fortnite-fix -h, --help     show this help

Environment:
  FORTNITE_APP             legendary app name (default: Fortnite)
  LEGENDARY_BIN            path to legendary (default: auto-detect)
  LEGENDARY_CONFIG_PATH    legendary config dir
                           (default: ~/.config/heroic/legendaryConfig/legendary)
  MIN_FREE_GB              free space warning threshold in GB (default: 5)

Exit codes: 0 success, 1 failure, 2 bad usage.
EOF
}

for arg in "$@"; do
  case "$arg" in
    -n|--dry-run) DRY=1 ;;
    --deep)       DEEP=1 ;;
    --no-clean)   CLEAN=0 ;;
    --no-verify)  VERIFY=0 ;;
    --all)        ALL=1 ;;
    -h|--help)    usage; exit 0 ;;
    *) printf 'Unknown argument: %s\n\n' "$arg" >&2; usage >&2; exit 2 ;;
  esac
done

# --- colors -----------------------------------------------------------------
if [ -t 1 ]; then
  B=$'\e[1m'; R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; N=$'\e[0m'
else
  B=''; R=''; G=''; Y=''; C=''; N=''
fi

info() { printf '%s[fortnite-fix]%s %s\n' "$C" "$N" "$*"; }
ok()   { printf '%s[  ok  ]%s %s\n' "$G" "$N" "$*"; }
warn() { printf '%s[ warn ]%s %s\n' "$Y" "$N" "$*"; }
err()  { printf '%s[ fail ]%s %s\n' "$R" "$N" "$*" >&2; }
die()  { err "$*"; exit 1; }

# --- log + lock -------------------------------------------------------------
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/fortnite-fix"
mkdir -p "$STATE" || die "cannot create $STATE"
LOG="$STATE/fix-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

exec 9>"$STATE/.lock"
if ! flock -n 9; then
  die "another fortnite-fix instance is already running"
fi

info "log: $LOG"

# --- prerequisites ----------------------------------------------------------
command -v python3 >/dev/null 2>&1 || die "python3 not found"

LEG=""
for cand in "${LEGENDARY_BIN:-}" "$(command -v legendary 2>/dev/null || true)" "$BUNDLED_LEG"; do
  if [ -n "$cand" ] && [ -x "$cand" ]; then LEG="$cand"; break; fi
done
[ -n "$LEG" ] || die "legendary not found (install Heroic or export LEGENDARY_BIN=/path/to/legendary)"
info "legendary: $LEG"

[ -f "$INSTALLED" ] || die "legendary config not found: $INSTALLED"

INSTALL_PATH="$(python3 -c '
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    raise SystemExit(0)
print(data.get(sys.argv[2], {}).get("install_path", ""))
' "$INSTALLED" "$APP")"

[ -n "$INSTALL_PATH" ] || die "Fortnite is not installed according to $INSTALLED"
[ -d "$INSTALL_PATH" ] || die "install directory does not exist: $INSTALL_PATH"
info "install path: $INSTALL_PATH"

# --- is the game or an update running? --------------------------------------
if pgrep -f 'FortniteClient-Win64-Shipping|FortniteLauncher\.exe|FortniteClient-Win64-Shipping_EAC' >/dev/null 2>&1; then
  die "Fortnite is running: close it completely and try again"
fi

if pgrep -f 'app\.asar\.unpacked.*/legendary' >/dev/null 2>&1; then
  die "legendary is already working (update or verify in progress): wait for it to finish and retry"
fi

# --- disk space -------------------------------------------------------------
FREE_GB="$(df -B1G --output=avail "$INSTALL_PATH" 2>/dev/null | tail -1 | tr -dc '0-9')"
if [ -n "$FREE_GB" ]; then
  if [ "$FREE_GB" -lt "$MIN_FREE_GB" ]; then
    warn "free space: ${FREE_GB} GB (at least ${MIN_FREE_GB} GB recommended for the repair)"
  else
    info "free space: ${FREE_GB} GB"
  fi
fi

# --- leftovers from interrupted updates --------------------------------------
PAKS="$INSTALL_PATH/FortniteGame/Content/Paks"
[ -d "$PAKS" ] || PAKS="$INSTALL_PATH"

leftovers=()
while IFS= read -r -d '' f; do leftovers+=("$f"); done < <(
  find "$PAKS" -type f \( -name '*.o.ucas' -o -name '*.o.utoc' \) -print0 2>/dev/null
)

if [ "${#leftovers[@]}" -eq 0 ]; then
  ok "no .o.ucas / .o.utoc leftovers"
else
  left_size="$(du -ch -- "${leftovers[@]}" 2>/dev/null | tail -1 | cut -f1)"
  n="${#leftovers[@]}"
  info "found $n leftover file(s) (${left_size}) from an interrupted update:"
  for f in "${leftovers[@]}"; do printf '         %s\n' "${f#"$INSTALL_PATH"/}"; done
  if [ "$DRY" -eq 1 ]; then
    warn "dry run: nothing removed"
  elif [ "$CLEAN" -eq 1 ]; then
    if rm -f -- "${leftovers[@]}"; then
      ok "removed $n file(s) (${left_size} freed)"
    else
      warn "partial removal: some files could not be deleted"
    fi
  else
    warn "--no-clean: skipping removal"
  fi
fi

# --- optional deep cleanup ---------------------------------------------------
if [ "$DEEP" -eq 1 ]; then
  PREFIX="$(python3 -c '
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    print(d.get(sys.argv[2], {}).get("winePrefix", ""))
except Exception:
    print("")
' "$HOME/.config/heroic/GamesConfig/$APP.json" "$APP")"
  [ -n "$PREFIX" ] || PREFIX="$HOME/Games/Heroic/Prefixes/$APP"
  SAVED="$PREFIX/drive_c/users/steamuser/AppData/Local/FortniteGame/Saved"

  if [ -d "$SAVED/Crashes" ]; then
    crash_size="$(du -sh "$SAVED/Crashes" 2>/dev/null | cut -f1)"
    if [ "$DRY" -eq 1 ]; then
      info "dry run: crash dumps to clean in $SAVED/Crashes (${crash_size:-0})"
    else
      find "$SAVED/Crashes" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null
      ok "crash dumps cleared (${crash_size:-0})"
    fi
  fi

  if [ "$DRY" -eq 0 ]; then
    LEGENDARY_CONFIG_PATH="$CFG" "$LEG" cleanup >/dev/null 2>&1 \
      && ok "legendary cleanup: temp files/metadata removed" \
      || warn "legendary cleanup failed (not fatal)"
  fi
fi

if [ "$DRY" -eq 1 ]; then
  info "dry run complete: nothing was changed"
  exit 0
fi

# --- verify / repair ---------------------------------------------------------
verify_app() {
  local app="$1"
  info "verify + repair: $app (may take a few minutes)"
  if LEGENDARY_CONFIG_PATH="$CFG" "$LEG" -y verify "$app"; then
    ok "$app: integrity confirmed / corrupt files restored"
    return 0
  fi
  err "$app: verify failed"
  return 1
}

rc=0
if [ "$VERIFY" -eq 1 ]; then
  if [ "$ALL" -eq 1 ]; then
    # every app name installed into the same folder (base game + DLCs)
    apps=()
    while IFS= read -r a; do apps+=("$a"); done < <(python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
for k, v in d.items():
    if v.get("install_path") == sys.argv[2]:
        print(k)
' "$INSTALLED" "$INSTALL_PATH")
    [ "${#apps[@]}" -gt 0 ] || apps=("$APP")
    for a in "${apps[@]}"; do verify_app "$a" || rc=1; done
  else
    verify_app "$APP" || rc=1
  fi
else
  warn "--no-verify: integrity check skipped"
fi

# --- summary ----------------------------------------------------------------
echo
if [ "$rc" -eq 0 ]; then
  ok "${B}done${N}"
else
  err "finished with errors: check the log"
fi
info "full log: $LOG"
info "to launch the game:  fortnite-heroic   (or from Heroic)"
[ "$rc" -eq 0 ] || info "if verify keeps failing:  legendary auth  (expired Epic login) or check your connection"

exit "$rc"
