#!/bin/sh
# PLA-32: que trabajos pesados del CI hacen falta. Lee por la entrada los archivos que cambiaron (uno por linea) y escribe
# rust=true|false y app=true|false (para $GITHUB_OUTPUT). Con --todo, o si no llega ningun archivo, los dos salen true.
#   rust: pruebas del nucleo. Solo lo que ellas compilan o leen.
#   app:  los dos E2E. Al reves, con la lista de lo que NO toca la app: un archivo nuevo o desconocido los corre.
if [ "$1" = "--todo" ]; then
  echo "rust=true"; echo "app=true"; exit 0
fi
lista=$(cat)
if [ -z "$lista" ]; then
  echo "rust=true"; echo "app=true"; exit 0
fi

# Si cambia el propio CI o esta seleccion, corre todo.
rust='^(rust/|test/vectores/|tool/coverage_rust_min\.txt$|tool/ci-areas\.sh$|\.github/workflows/tests\.yml$)'
ajeno='^(docs/|\.githooks/|rust/solokey-core/(tests|fuzz)/|rust/cobertura|rust/[^/]*\.ps1$|LICENSE$|\.gitignore$|\.gitattributes$)|\.md$'
# De tool/, test/ y .github/ solo estos llegan a los E2E.
ajeno_salvo='^(tool/|test/|\.github/)'
usados='^(tool/(canario|guardia_kgp)\.dart$|tool/ci-areas\.sh$|test/vectores/|\.github/workflows/tests\.yml$)'

if printf '%s\n' "$lista" | grep -qE "$rust"; then echo "rust=true"; else echo "rust=false"; fi

resto=$(printf '%s\n' "$lista" | grep -vE "$ajeno")
if printf '%s\n' "$resto" | grep -qE "$usados" || printf '%s\n' "$resto" | grep -vE "$ajeno_salvo" | grep -q .; then
  echo "app=true"
else
  echo "app=false"
fi
