#!/usr/bin/env bash
set -euo pipefail

# Zgradi image glede na spremenljivke okolja in zažene Claude Code
# v trenutnem projektu. Navodila so v README.md.

image=java-cloude-code-container
image_dir="$(dirname "$(readlink -f "$0")")"

if [[ $(id -u) -eq 0 ]]; then
  echo "Napaka: skripte ne zaganjaj kot root." >&2
  exit 1
fi
if [[ ! -d "$PWD/.git" ]]; then
  echo "Napaka: zaženi v korenski mapi repozitorija git." >&2
  exit 1
fi

echo "Pripravljam image (prvič lahko traja nekaj minut) ..." >&2
docker build -q \
  --build-arg UID="$(id -u)" \
  --build-arg CLAUDE_VERSION="${CLAUDE_VERSION:-stable}" \
  --build-arg CLAUDE_CACHEBUST="${CLAUDE_CACHEBUST:-0}" \
  --build-arg MAVEN_VERSION="${MAVEN_VERSION:-3.9.16}" \
  -t "$image" "$image_dir" > /dev/null

exec docker run --rm -it \
  --cap-drop=ALL \
  --security-opt=no-new-privileges \
  -v "$PWD":/workspace \
  --mount type=bind,source="$PWD/.git",target=/workspace/.git,readonly \
  -v claude-config:/home/dev/.claude \
  -v claude-m2:/home/dev/.m2 \
  "$image" "$@"
