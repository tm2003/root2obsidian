#!/usr/bin/env bash
# collect.sh – Obsidian-Einstellungen aus dem Vault ins Repo holen
# Nutzung: scripts/collect.sh [VAULT-PFAD]   (Standard: /mnt/d/Vault)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VAULT="${1:-${OBSIDIAN_VAULT:-/mnt/d/Vault}}"
OBS="$VAULT/${OBSIDIAN_CONFIG_DIR:-.obsidian}"

# Welche Einstellungsdateien ins Repo gehören
CONFIG_FILES=(app appearance community-plugins core-plugins daily-notes graph zk-prefixer)

# Plugins, deren Einstellungen nie ins Repo sollen (IDs)
EXCLUDE_PLUGINS=()

# Template-Ordner, falls Templater keinen vorgibt
DEFAULT_TEMPLATES="99 - Meta/Templates"

# graph.json: Ansichtszustand entfernen (ändert sich bei jedem Zoomen/Aufklappen)
GRAPH_FILTER='del(.scale, .close) | with_entries(select(.key | startswith("collapse-") | not))'

# Plugin-Einstellungen: Werte von Schlüsseln, die nach Geheimnis klingen, ersetzen
SECRET_KEY_RE='(api[-_]?key|apikey|token|secret|password|passwd|passphrase|credential|private[-_]?key|access[-_]?key|bearer|webhook|cookie|session[-_]?id|license[-_]?key|auth(?!or))'
REDACT_FILTER='walk(if type == "object" then with_entries(
  if (.key | test($re; "i")) and (.value | type == "string") and (.value != "")
  then .value = "__REDACTED__" else . end) else . end)'

# Muster für Tokens/Keys, die nie ins Repo dürfen
SECRET_RE='\b(sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30,}|xox[abprs]-[A-Za-z0-9-]{10,})'

die() { echo "Fehler: $*" >&2; exit 1; }
command -v jq >/dev/null || die "jq nicht gefunden"
[[ -d "$OBS" ]] || die "Konfigurationsordner nicht gefunden: $OBS"

# JSON mit jq filtern/normalisieren und mit Rechten 644 ablegen
# put_json QUELLE ZIEL [FILTER [weitere jq-Argumente…]]
put_json() {
  local src="$1" dst="$2" filter="${3:-.}" tmp
  shift 2
  [[ $# -gt 0 ]] && shift
  tmp="$(mktemp)"
  jq "$@" "$filter" "$src" > "$tmp"
  mkdir -p "$(dirname "$dst")"
  install -m 644 "$tmp" "$dst"
  rm -f "$tmp"
}

echo "Vault: $VAULT"

# 1) Grundeinstellungen
mkdir -p "$REPO/config"
for name in "${CONFIG_FILES[@]}"; do
  src="$OBS/$name.json"
  if [[ ! -f "$src" ]]; then
    echo "  – $name.json fehlt im Vault, übersprungen"
    continue
  fi
  filter='.'
  [[ "$name" == graph ]] && filter="$GRAPH_FILTER"
  put_json "$src" "$REPO/config/$name.json" "$filter"
  echo "  config/$name.json"
done

# 2) Snippets spiegeln (Vault ist die Quelle)
shopt -s nullglob
mkdir -p "$REPO/snippets"
for f in "$OBS/snippets/"*.css; do
  install -m 644 "$f" "$REPO/snippets/"
done
for f in "$REPO/snippets/"*.css; do
  if [[ ! -f "$OBS/snippets/$(basename "$f")" ]]; then
    rm -- "$f"
    echo "  entfernt: snippets/$(basename "$f")"
  fi
done
css=("$REPO/snippets/"*.css)
echo "  snippets/ (${#css[@]} Dateien)"

# 3) Plugins: Einstellungen ohne Geheimnisse + Versionsliste
rm -rf "$REPO/config/plugins"
lock='[]'
if [[ -f "$OBS/community-plugins.json" ]]; then
  while IFS= read -r id; do
    [[ " ${EXCLUDE_PLUGINS[*]} " == *" $id "* ]] && { echo "  – Plugin $id ausgeschlossen"; continue; }
    pdir="$OBS/plugins/$id"
    if [[ ! -f "$pdir/manifest.json" ]]; then
      echo "  – Plugin $id nicht installiert, übersprungen"
      continue
    fi
    ver="$(jq -r '.version' "$pdir/manifest.json")"
    lock="$(jq --arg id "$id" --arg v "$ver" '. + [{id: $id, version: $v}]' <<<"$lock")"
    if [[ -f "$pdir/data.json" ]]; then
      put_json "$pdir/data.json" "$REPO/config/plugins/$id/data.json" "$REDACT_FILTER" --arg re "$SECRET_KEY_RE"
      echo "  config/plugins/$id/data.json"
    fi
  done < <(jq -r '.[]' "$OBS/community-plugins.json")
fi
tmp="$(mktemp)"
jq '{plugins: .}' <<<"$lock" > "$tmp"
install -m 644 "$tmp" "$REPO/plugins.lock.json"
rm -f "$tmp"
echo "  plugins.lock.json ($(jq length <<<"$lock") Plugins)"

# 4) Templates spiegeln (Ordner aus den Templater-Einstellungen)
tpl=""
if [[ -f "$OBS/plugins/templater-obsidian/data.json" ]]; then
  tpl="$(jq -r '.templates_folder // empty' "$OBS/plugins/templater-obsidian/data.json")"
fi
tpl="${tpl:-$DEFAULT_TEMPLATES}"
if [[ -d "$VAULT/$tpl" ]]; then
  rm -rf "$REPO/templates"
  cp -r "$VAULT/$tpl" "$REPO/templates"
  chmod -R u=rwX,go=rX "$REPO/templates"
  echo "  templates/ (aus \"$tpl\")"
else
  echo "  – Template-Ordner \"$tpl\" nicht gefunden"
fi

# 5) Kontrolle auf Geheimnisse
check=()
for d in config snippets templates; do
  [[ -d "$REPO/$d" ]] && check+=("$REPO/$d")
done
if grep -rEn "$SECRET_RE" "${check[@]}"; then
  die "mögliche Geheimnisse gefunden – nicht committen!"
fi

echo
git -C "$REPO" status --short
