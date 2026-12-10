#!/bin/sh
# PLA-34: antes de compartir, busca en lo que se va a subir (archivos y mensajes de los commits) los patrones de una lista
# local que no se versiona, porque la lista misma es privada: <carpeta de git comun>/info/privacidad.txt, o la que diga
# SOLOKEY_PRIVACIDAD. Una expresion regular extendida por linea, sin distinguir mayusculas; las que empiezan con "ruta:"
# se comparan con los nombres de archivo; # comenta.
# Lee por la entrada lo que git le pasa al hook pre-push: <ref> <sha> <ref remota> <sha remoto>.
# Sin lista (otro equipo, el CI) avisa y deja pasar. Sale 0 si no hay nada y 1 si algo sale o la lista no se entiende.

lista=${SOLOKEY_PRIVACIDAD:-$(git rev-parse --git-common-dir)/info/privacidad.txt}
if [ ! -f "$lista" ]; then
  echo "[privacidad] sin lista local ($lista): no se busca nada."
  exit 0
fi
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
# Una linea vacia en la lista coincidiria con todo.
tr -d '\r' < "$lista" | grep -vE '^[[:space:]]*(#|$)' > "$tmp/todo"
grep -v '^ruta:' "$tmp/todo" > "$tmp/texto"
sed -n 's/^ruta://p' "$tmp/todo" > "$tmp/rutas"

malos=0
# revisar <que> <codigo de grep>: 0 es que hay algo, 1 que no, y otro que la expresion esta mal.
revisar() {
  case "$2" in
    0) echo "[privacidad] $1:" >&2; head -n 15 "$tmp/hit" >&2; malos=1 ;;
    1) ;;
    *) echo "[privacidad] no se pudo buscar ($1): revisa las expresiones de $lista" >&2; malos=1 ;;
  esac
}

while read -r _ sha _ remoto; do
  case "$sha" in *[!0]*) ;; *) continue ;; esac
  if [ -s "$tmp/texto" ]; then
    git grep -n -I -i -E -f "$tmp/texto" "$sha" -- . < /dev/null > "$tmp/hit"
    revisar "en los archivos" $?
    if git cat-file -e "$remoto^{commit}" 2>/dev/null; then
      git log --format='%h %s %b' "$remoto..$sha" < /dev/null > "$tmp/log"
    else
      git log --format='%h %s %b' "$sha" --not --remotes < /dev/null > "$tmp/log"
    fi
    grep -i -E -f "$tmp/texto" "$tmp/log" > "$tmp/hit"
    revisar "en los mensajes de commit" $?
  fi
  if [ -s "$tmp/rutas" ]; then
    git ls-tree -r --name-only "$sha" < /dev/null > "$tmp/nombres"
    grep -i -E -f "$tmp/rutas" "$tmp/nombres" > "$tmp/hit"
    revisar "archivos que no se publican" $?
  fi
done

if [ "$malos" != 0 ]; then
  echo "[privacidad] BLOQUEADO: quita lo de arriba antes de subir (PLA-34)." >&2
  exit 1
fi
exit 0
