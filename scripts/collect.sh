#!/usr/bin/env bash
# collect.sh – Obsidian-Einstellungen aus dem Vault ins Repo holen
# Nutzung: scripts/collect.sh [VAULT-PFAD]   (Standard: /mnt/d/Vault)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VAULT="${1:-${OBSIDIAN_VAULT:-/mnt/d/Vault}}"
OBS="$VAULT/${OBSIDIAN_CONFIG_DIR:-.obsidian}"

# Welche Einstellungsdateien ins Repo gehören
CONFIG_FILES=(app appearance community-plugins core-plugins daily-notes graph zk-prefixer)

# graph.json: Ansichtszustand entfernen (ändert sich bei jedem Zoomen/Aufklappen)
GRAPH_FILTER='del(.scale, .close) | with_entries(select(.key | startswith("collapse-") | not))'

# Muster für Tokens/Keys, die nie ins Repo dürfen
SECRET_RE='\b(sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30,}|xox[abprs]-[A-Za-z0-9-]{10,})'

die() { echo "Fehler: $*" >&2; exit 1; }
command -v jq >/dev/null || die "jq nicht gefunden"
[[ -d "$OBS" ]] || die "Konfigurationsordner nicht gefunden: $OBS"

# JSON mit jq filtern/normalisieren und mit Rechten 644 ablegen
put_json() {  # $1 Quelle, $2 Ziel, $3 jq-Filter
  local tmp
  tmp="$(mktemp)"
  jq "${3:-.}" "$1" > "$tmp"
  install -m 644 "$tmp" "$2"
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

# 3) Kontrolle auf Geheimnisse
if grep -rEn "$SECRET_RE" "$REPO/config" "$REPO/snippets"; then
  die "mögliche Geheimnisse gefunden – nicht committen!"
fi

echo
git -C "$REPO" status --short
