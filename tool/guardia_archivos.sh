#!/bin/sh
# PLA-25: guardia de archivos de texto rotos. Mira lo que esta en el stage (lo que se va a commitear, no el disco)
# y rechaza, en .dart, .ps1, .sh y .md:
#   - bytes nulos o BOM de UTF-16 (un archivo guardado en UTF-16 o con un nulo colado; casi entra uno en tool/canario.dart
#     el 2026-12-03);
#   - caracteres de control que no son tabulador, salto de linea ni retorno (una barra invertida mal escapada deja un \b o
#     un \t dentro de una ruta; paso en el CHANGELOG con `.\tool\build.ps1`).
# Sale 0 si todo esta bien y 1 si algo sale, diciendo el archivo y el motivo. Lo llama .githooks/pre-commit antes de
# decidir si hay .dart, asi tambien cubre commits que solo tocan scripts o docs.

lista=$(git diff --cached --name-only --diff-filter=ACM | grep -E '\.(dart|ps1|sh|md)$')
[ -z "$lista" ] && exit 0

malos=$(printf '%s\n' "$lista" | while IFS= read -r f; do
  cabeza=$(git show ":$f" | head -c 2 | od -An -tx1 | tr -d ' \n')
  case "$cabeza" in
    fffe|feff) echo "  $f: empieza con el BOM de UTF-16 (guardalo en UTF-8)"; continue ;;
  esac
  nulos=$(git show ":$f" | LC_ALL=C tr -cd '\000' | wc -c | tr -d ' ')
  if [ "$nulos" != "0" ]; then
    echo "  $f: $nulos bytes nulos (UTF-16 o archivo roto)"; continue
  fi
  ctrl=$(git show ":$f" | LC_ALL=C tr -cd '\001-\010\013\014\016-\037' | wc -c | tr -d ' ')
  if [ "$ctrl" != "0" ]; then
    echo "  $f: $ctrl caracteres de control (una barra invertida mal escapada deja un caracter invisible dentro del texto)"
  fi
done)

if [ -n "$malos" ]; then
  echo "[guardia-archivos] BLOQUEADO: archivos de texto rotos en el stage (PLA-25):" >&2
  printf '%s\n' "$malos" >&2
  exit 1
fi
exit 0
