#!/usr/bin/env bash
# Verifica las reglas mecánicas del playbook. Sale con código 1 si encuentra errores.
#
# 1. Cada .es.md tiene su .en.md y viceversa.
# 2. Ambas versiones tienen la misma composición: headings, filas de tabla y bloques de código.
# 3. Los links relativos apuntan a archivos que existen y al mismo idioma.
# 4. Cada referencia `archivo.md` §N (o §N del propio archivo) apunta a un heading que existe.
# 5. Plantillas AGENTS.md raíz ≤ 200 líneas; de módulo ≤ 150.
# 6. El español no usa voseo.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ERRORS=0
fail() { echo "ERROR: $*"; ERRORS=$((ERRORS + 1)); }

DOC_DIRS=(base backend/conventions backend/templates backend/examples backend/ports
  frontend/conventions frontend/templates frontend/examples frontend/ports templates)

mapfile -t ES_FILES < <(for d in "${DOC_DIRS[@]}"; do find "$d" -maxdepth 1 -name '*.es.md'; done | sort)
mapfile -t EN_FILES < <(for d in "${DOC_DIRS[@]}"; do find "$d" -maxdepth 1 -name '*.en.md'; done | sort)

# Cuenta líneas que coinciden fuera o dentro de bloques de código, según el tipo.
count() {
  local kind="$1" file="$2"
  tr -d '\r' < "$file" | awk -v kind="$kind" '
    /^```/ { fences++; inside = !inside; next }
    !inside && kind == "heading" && /^#/ { n++ }
    !inside && kind == "table" && /^\|/ { n++ }
    END { if (kind == "fence") print fences + 0; else print n + 0 }'
}

# 1 y 2. Pares y composición.
for es in "${ES_FILES[@]}"; do
  en="${es%.es.md}.en.md"
  if [[ ! -f "$en" ]]; then fail "$es no tiene versión en inglés"; continue; fi
  for kind in heading table fence; do
    a="$(count "$kind" "$es")"; b="$(count "$kind" "$en")"
    [[ "$a" == "$b" ]] || fail "$es / $en: $kind $a vs $b"
  done
done
for en in "${EN_FILES[@]}"; do
  [[ -f "${en%.en.md}.es.md" ]] || fail "$en no tiene fuente en español"
done

# 3 y 4. Links y referencias §: se resuelven con perl para leer cada línea una sola vez.
REF_ERRORS="$(perl -e '
  use strict; use warnings; use utf8; binmode(STDOUT, ":encoding(UTF-8)");
  my $errors = 0;
  my %headings;
  sub slurp { my ($f) = @_; open(my $h, "<:encoding(UTF-8)", $f) or return (); my @l = <$h>; close $h; s/\r?\n$// for @l; return @l; }
  sub sections {
    my ($f) = @_;
    return $headings{$f} if $headings{$f};
    my %s; my $in = 0;
    for (slurp($f)) {
      if (/^```/) { $in = !$in; next; }
      next if $in;
      $s{$1} = 1 if /^#{2,4}\s+(\d+(?:\.\d+)?)[.\s]/;
    }
    return $headings{$f} = \%s;
  }
  sub side_dirs {
    my ($f) = @_;
    return ("base") if $f =~ m{^(base|templates)/};
    my ($side) = $f =~ m{^(backend|frontend)/};
    return map { "$side/$_" } qw(conventions ports examples templates), ("base");
  }
  sub resolve {
    my ($from, $name, $lang) = @_;
    my $base = $name; $base =~ s{.*/}{};
    for my $dir (side_dirs($from), "base") {
      my $candidate = "$dir/$base.$lang.md";
      return $candidate if -f $candidate;
    }
    return undef;
  }
  for my $file (@ARGV) {
    my ($lang) = $file =~ /\.(es|en)\.md$/;
    my $other = $lang eq "es" ? "en" : "es";
    (my $dir = $file) =~ s{/[^/]*$}{};
    my $in = 0; my $n = 0;
    for my $line (slurp($file)) {
      $n++;
      if ($line =~ /^```/) { $in = !$in; next; }
      next if $in;
      while ($line =~ /\]\(([^)\s#]+)(#[^)]*)?\)/g) {
        my $target = $1;
        next if $target =~ m{^[a-z]+:};
        if (!-e "$dir/$target") { print "ERROR: $file:$n link roto: $target\n"; $errors++; }
        if ($target =~ /\.$other\.md$/) { print "ERROR: $file:$n link a otro idioma: $target\n"; $errors++; }
      }
      while ($line =~ /(?:([\w.\/-]+?)\.md\S*\s+)?((?:§\d+(?:\.\d+)?(?:[–-]\d+)?(?:,\s*)?)+)/g) {
        my ($name, $chain) = ($1, $2);
        my $target = defined $name ? resolve($file, $name, $lang) : $file;
        if (!defined $target) { next if $name =~ /^(README|AGENTS|CHANGELOG|VERSION)$/; print "ERROR: $file:$n no se encuentra $name.md\n"; $errors++; next; }
        while ($chain =~ /§(\d+(?:\.\d+)?)(?:[–-](\d+))?/g) {
          for my $s (grep { defined } ($1, $2)) {
            next if sections($target)->{$s};
            print "ERROR: $file:$n $target no tiene la sección $s\n"; $errors++;
          }
        }
      }
    }
  }
  exit($errors > 0 ? 1 : 0);
' "${ES_FILES[@]}" "${EN_FILES[@]}" 2>&1)" || true
if [[ -n "$REF_ERRORS" ]]; then
  echo "$REF_ERRORS"
  ERRORS=$((ERRORS + $(printf '%s\n' "$REF_ERRORS" | grep -c '^ERROR')))
fi

# 5. Límites de plantillas.
for f in backend/templates/AGENTS*.md frontend/templates/AGENTS*.md templates/AGENTS*.md; do
  lines="$(wc -l < "$f")"
  (( lines <= 200 )) || fail "$f tiene $lines líneas (máximo 200)"
done
for f in backend/templates/module-AGENTS*.md frontend/templates/module-AGENTS*.md; do
  lines="$(wc -l < "$f")"
  (( lines <= 150 )) || fail "$f tiene $lines líneas (máximo 150)"
done

# 6. Voseo en español.
VOSEO='\b(vos|usá|hacé|poné|tenés|podés|querés|sabés|fijate|agregá|creá|corré|mirá|decí|abrí|configurá|ejecutá|revisá|copiá|completá|borrá|elegí|escribí|preguntá|evitá|probá|ubicá|leé|tené|andá|seguí|pensá|guardá|cambiá|movés|necesitás)\b'
while IFS= read -r hit; do
  fail "voseo: $hit"
done < <(grep -nEiw "$VOSEO" "${ES_FILES[@]}" README.md AGENTS.md CHANGELOG.md 2>/dev/null || true)

if (( ERRORS > 0 )); then
  echo "check-playbook: $ERRORS error(es)."
  exit 1
fi
echo "check-playbook: OK (${#ES_FILES[@]} pares)."
