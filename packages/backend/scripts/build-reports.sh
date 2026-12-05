#!/bin/bash

set -euo pipefail
shopt -s nullglob

# Paths are relative to the package root, which is where `pnpm exec` runs
# tailwindcss and where the stdin stylesheet below is resolved from.
cd "$(dirname "$0")/.."

REPORTS_DIR="./assets/templates/reports"

TEMPLATES=("$REPORTS_DIR"/*.ejs)
if [ ${#TEMPLATES[@]} -eq 0 ]; then
  echo "No report templates found in $REPORTS_DIR" >&2
  exit 1
fi

for FILE in "${TEMPLATES[@]}"
do
  TEMPLATE="$(basename "$FILE" .ejs)"
  echo "Building template $TEMPLATE..."

  STYLESHEET="$(printf '@import "tailwindcss" source(none);\n@source "%s";\n' "$FILE")"

  for CSS_FILE in "$REPORTS_DIR/$TEMPLATE".css "$REPORTS_DIR/$TEMPLATE".*.css; do
    [[ -f "$CSS_FILE" && "$CSS_FILE" != *.tailwind.css ]] || continue
    echo "  Including CSS file $CSS_FILE..."
    STYLESHEET+="$(printf '\n@import "%s";' "$CSS_FILE")"
  done

  printf '%s\n' "$STYLESHEET" | pnpm exec tailwindcss -i - -o "$REPORTS_DIR/${TEMPLATE}.tailwind.css"
done
