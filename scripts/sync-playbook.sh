#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Uso: sync-playbook.sh --target <ruta> --stack <nestjs|go|angular|react|react-native> [--lang es|en] [--init] [--force] [--playbook <ruta>]

Copia base común + convenciones del lado, el port del stack, un ejemplo y la plantilla de módulo
a <ruta>/docs/playbook.
El idioma por defecto es es. Con --init crea AGENTS.md desde la plantilla del lado si no existe.
Con --init --force la reemplaza.

Lados: nestjs, go -> backend; angular, react, react-native -> frontend.
EOF
}

TARGET=""
STACK=""
PLAYBOOK_LANG="es"
INIT="false"
FORCE="false"
PLAYBOOK_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="${2:-}"; shift 2 ;;
    --stack) STACK="${2:-}"; shift 2 ;;
    --lang) PLAYBOOK_LANG="${2:-}"; shift 2 ;;
    --playbook) PLAYBOOK_ROOT="${2:-}"; shift 2 ;;
    --init) INIT="true"; shift ;;
    --force) FORCE="true"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -z "$TARGET" || -z "$STACK" ]]; then
  usage
  exit 1
fi

case "$PLAYBOOK_LANG" in
  es|en) ;;
  *) echo "Idioma inválido: $PLAYBOOK_LANG (usar es o en)" >&2; exit 1 ;;
esac

case "$STACK" in
  nestjs) SIDE="backend"; EXAMPLE="module-posts" ;;
  go) SIDE="backend"; EXAMPLE="module-posts-go" ;;
  angular|react|react-native) SIDE="frontend"; EXAMPLE="module-projects" ;;
  *) echo "Stack inválido: $STACK" >&2; exit 1 ;;
esac

if [[ "$STACK" == "go" ]]; then
  AGENT_TEMPLATE="AGENTS.go"
  MODULE_TEMPLATE="module-AGENTS.go"
else
  AGENT_TEMPLATE="AGENTS"
  MODULE_TEMPLATE="module-AGENTS"
fi

if [[ ! -d "$PLAYBOOK_ROOT/base" || ! -d "$PLAYBOOK_ROOT/$SIDE" ]]; then
  echo "El playbook no tiene la estructura esperada (base/ y $SIDE/)" >&2
  exit 1
fi

validate_bilingual() {
  local dir="$1"
  local file other
  for file in "$dir"/*.es.md; do
    [[ -e "$file" ]] || continue
    other="${file%.es.md}.en.md"
    [[ -f "$other" ]] || { echo "Missing English translation: $(basename "$file")" >&2; exit 1; }
  done
  for file in "$dir"/*.en.md; do
    [[ -e "$file" ]] || continue
    other="${file%.en.md}.es.md"
    [[ -f "$other" ]] || { echo "Missing Spanish source: $(basename "$file")" >&2; exit 1; }
  done
}

validate_bilingual "$PLAYBOOK_ROOT/base"
for sub in conventions templates examples ports; do
  validate_bilingual "$PLAYBOOK_ROOT/$SIDE/$sub"
done

mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"
DOCS="$TARGET/docs/playbook"

rm -rf "$DOCS/conventions" "$DOCS/ports" "$DOCS/examples" "$DOCS/templates"
mkdir -p "$DOCS/conventions" "$DOCS/ports" "$DOCS/examples" "$DOCS/templates"

copy_lang_docs() {
  local source_dir="$1"
  local dest_dir="$2"
  local file base
  while IFS= read -r -d '' file; do
    base="$(basename "$file" ".$PLAYBOOK_LANG.md").md"
    cp "$file" "$dest_dir/$base"
  done < <(find "$source_dir" -maxdepth 1 -type f -name "*.$PLAYBOOK_LANG.md" -print0)
}

copy_lang_docs "$PLAYBOOK_ROOT/base" "$DOCS/conventions"
copy_lang_docs "$PLAYBOOK_ROOT/$SIDE/conventions" "$DOCS/conventions"
cp "$PLAYBOOK_ROOT/$SIDE/ports/$STACK.$PLAYBOOK_LANG.md" "$DOCS/ports/$STACK.md"
cp "$PLAYBOOK_ROOT/$SIDE/examples/$EXAMPLE.$PLAYBOOK_LANG.md" "$DOCS/examples/$EXAMPLE.md"
cp "$PLAYBOOK_ROOT/$SIDE/templates/$MODULE_TEMPLATE.$PLAYBOOK_LANG.md" "$DOCS/templates/module-AGENTS.md"

# Los documentos se copian sin el sufijo de idioma; los links internos también.
while IFS= read -r -d '' file; do
  TMP="$(mktemp)"
  sed "s/\.$PLAYBOOK_LANG\.md/.md/g" "$file" > "$TMP"
  mv "$TMP" "$file"
done < <(find "$DOCS" -type f -name '*.md' -print0)

COMMIT="uncommitted"
ORIGIN="local"
if git -C "$PLAYBOOK_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  COMMIT="$(git -C "$PLAYBOOK_ROOT" rev-parse --short HEAD 2>/dev/null || echo uncommitted)"
  ORIGIN="$(git -C "$PLAYBOOK_ROOT" remote get-url origin 2>/dev/null || echo local)"
fi
DATE="$(date +%F)"

if [[ "$PLAYBOOK_LANG" == "es" ]]; then
  cat > "$DOCS/VERSION.md" <<EOF
# Playbook

- Lado: $SIDE
- Stack: $STACK
- Idioma: $PLAYBOOK_LANG
- Origen: $ORIGIN
- Commit: $COMMIT
- Sincronizado: $DATE
- Ejemplo: $EXAMPLE.md

Copia gestionada. No editar a mano: se regenera con \`scripts/sync-playbook\` del repositorio del
playbook. Si hay cambios locales en estos archivos, se pierden en la próxima sincronización.
EOF
else
  cat > "$DOCS/VERSION.md" <<EOF
# Playbook

- Side: $SIDE
- Stack: $STACK
- Language: $PLAYBOOK_LANG
- Source: $ORIGIN
- Commit: $COMMIT
- Synced: $DATE
- Example: $EXAMPLE.md

Managed copy. Do not edit by hand: it is regenerated with \`scripts/sync-playbook\` from the
playbook repository. Local changes to these files are lost on the next sync.
EOF
fi

if [[ ! -f "$TARGET/AGENTS.md" || ( "$INIT" == "true" && "$FORCE" == "true" ) ]]; then
  if [[ "$INIT" == "true" ]]; then
    cp "$PLAYBOOK_ROOT/$SIDE/templates/$AGENT_TEMPLATE.$PLAYBOOK_LANG.md" "$TARGET/AGENTS.md"
    TMP="$(mktemp)"
    sed "s/{{port}}/$STACK/g" "$TARGET/AGENTS.md" > "$TMP"
    mv "$TMP" "$TARGET/AGENTS.md"
    if [[ "$PLAYBOOK_LANG" == "es" ]]; then
      echo "AGENTS.md creado desde $SIDE/templates/$AGENT_TEMPLATE.es.md. Completar los {{placeholders}}."
    else
      echo "AGENTS.md created from $SIDE/templates/$AGENT_TEMPLATE.en.md. Fill in the {{placeholders}}."
    fi
  else
    if [[ "$PLAYBOOK_LANG" == "es" ]]; then
      echo "ADVERTENCIA: no existe AGENTS.md. Usar --init para crearlo desde la plantilla." >&2
    else
      echo "WARNING: AGENTS.md not found. Use --init to create it from the template." >&2
    fi
  fi
fi

if [[ -f "$TARGET/AGENTS.md" ]] && grep -q '{{' "$TARGET/AGENTS.md"; then
  if [[ "$PLAYBOOK_LANG" == "es" ]]; then
    echo "ADVERTENCIA: AGENTS.md tiene placeholders sin completar:" >&2
  else
    echo "WARNING: AGENTS.md has unfilled placeholders:" >&2
  fi
  grep -n '{{' "$TARGET/AGENTS.md" >&2 || true
fi

if [[ "$PLAYBOOK_LANG" == "es" ]]; then
  echo "Playbook $SIDE sincronizado en $DOCS (stack: $STACK, idioma: $PLAYBOOK_LANG)."
else
  echo "Playbook $SIDE synced to $DOCS (stack: $STACK, language: $PLAYBOOK_LANG)."
fi
