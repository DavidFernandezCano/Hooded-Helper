#!/usr/bin/env bash
# =============================================================================
# tools/compilar.sh [entrada.ahk]
# Compila Hooded Helper a HoodedHelper.exe (AutoHotkey v2, 64 bits) bajo Wine y prepara la distribución:
#   dist/HoodedHelper/          exe + .ahk + lib/ consejos/ data/ builds/ assets/ LEEME.md config.ini mis_notas.txt
#   dist/HoodedHelper_vX.Y.zip  lo mismo comprimido (sin estado/, errores, zonas/frases desconocidas, backup/)
#   dist/SHA256SUMS.txt         "sha256  HoodedHelper_vX.Y.zip" (subirlo a la release junto al zip)
#
# entrada.ahk: nombre del script principal dentro de la carpeta del programa (por defecto HoodedHelper.ahk;
# si no existe, PoE2Consejero.ahk). En dist/ siempre se llama HoodedHelper.ahk.
#
# El .exe NO incrusta los datos: lee consejos/, data/, builds/, assets/, config.ini... de su carpeta, como el
# .ahk, así que el actualizador y el usuario pueden cambiarlos. El código (lib\*.ahk) sí va dentro del .exe
# (Ahk2Exe une los #Include); lib/ y el .ahk se incluyen en el zip solo como fuente / alternativa sin exe.
#
# Cómo compila: Ahk2Exe.exe no se puede descargar en este entorno (GitHub solo da el código fuente, que es
# un script AHK v1 y aquí solo hay AHK v2), así que este script hace lo mismo que Ahk2Exe con una base .exe:
#   1. tools/compilar.py une el script y sus #Include (un archivo, UTF-8) y genera la info de versión a partir
#      de las directivas ;@Ahk2Exe-Set* (del script o de tools/ahk2exe_directivas.txt).
#   2. Copia AutoHotkey64.exe (v2) como HoodedHelper.exe y tools/compilar.ahk, ejecutado con AutoHotkey bajo
#      Wine, mete con la API de Windows (UpdateResource) el script como RCDATA #1, la versión y el icono.
# En Windows, con Ahk2Exe instalado, se puede usar en su lugar tools/compilar.bat (resultado equivalente).
#
# Variables: SRC (carpeta del programa; por defecto la carpeta padre de tools/), DIST (por defecto $SRC/dist),
#            AHK_EXE (base; por defecto /home/claude/ahk/ahkbin/AutoHotkey64.exe), ZIPVER (p. ej. 1.0).
# =============================================================================
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
SRC="${SRC:-$(dirname "$HERE")}"
DIST="${DIST:-$SRC/dist}"
AHKHOME="${AHKHOME:-/home/claude/ahk}"
BASE="${AHK_EXE:-$AHKHOME/ahkbin/AutoHotkey64.exe}"
RUN_AHK="$AHKHOME/run_ahk.sh"
ENTRADA="${1:-HoodedHelper.ahk}"
winpath() { local p; p="$(readlink -f "$1")"; printf 'Z:%s' "${p//\//\\}"; }

if [ ! -f "$SRC/$ENTRADA" ]; then
  if [ -f "$SRC/PoE2Consejero.ahk" ]; then
    echo "compilar: no existe $ENTRADA, uso PoE2Consejero.ahk"; ENTRADA=PoE2Consejero.ahk
  else
    echo "compilar: no encuentro $SRC/$ENTRADA ni PoE2Consejero.ahk" >&2; exit 1
  fi
fi
[ -f "$BASE" ] || { echo "compilar: falta la base $BASE" >&2; exit 1; }
[ -x "$RUN_AHK" ] || { echo "compilar: falta $RUN_AHK" >&2; exit 1; }

TMP="$(mktemp -d /tmp/hh_compilar.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

echo "== 1/4 preprocesado ($ENTRADA)"
python3 -I "$HERE/compilar.py" "$SRC/$ENTRADA" "$TMP" \
  --directivas "$HERE/ahk2exe_directivas.txt" --icono "$SRC/assets/icono.ico" --winpath | tee "$TMP/info.txt"
VERSION="$(sed -n 's/^info\.FileVersion=//p' "$TMP/info.txt")"
if [ -z "${ZIPVER:-}" ]; then
  # 1.0.0 -> 1.0 ; 1.2.3 -> 1.2.3
  ZIPVER="$(echo "${VERSION:-1.0}" | sed -E 's/^([0-9]+\.[0-9]+)(\.0)+$/\1/')"
fi

echo "== 2/4 comprobación de sintaxis del script unido (AutoHotkey /Validate)"
# Se deja junto a la carpeta del programa para que A_ScriptDir sea el mismo; /Validate solo carga y sale.
cp "$TMP/script_unido.ahk" "$SRC/.compilar_validar.ahk"
validar() {
  export WINEPREFIX="${AHK_WINEPREFIX:-$AHKHOME/.wineprefix}" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
  local rundir="/run/user/$(id -u)"
  [ -d "$rundir" ] || { mkdir -p "$rundir" && chmod 700 "$rundir"; } 2>/dev/null
  export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-$rundir}"
  case "${LC_ALL:-${LANG:-}}" in *UTF-8*|*utf8*) ;; *) export LC_ALL=C.UTF-8 ;; esac
  (
    flock 9
    xvfb-run -a bash -c 'timeout -k 3 30 "$@"; rc=$?; wineserver -k >/dev/null 2>&1; exit $rc' _ \
      /usr/lib/wine/wine64 "$BASE" /ErrorStdOut=UTF-8 /Validate "$(winpath "$SRC/.compilar_validar.ahk")"
  ) 9>"$WINEPREFIX.lock" 2>&1 | grep -v -E '^X connection to|syswow64|^wine: configuration in'
  return "${PIPESTATUS[0]}"
}
set +e
validar >"$TMP/validate.txt" 2>&1
rc=$?
set -e
rm -f "$SRC/.compilar_validar.ahk"
if [ $rc -ne 0 ] || grep -qE '==>|Error' "$TMP/validate.txt"; then
  cat "$TMP/validate.txt"; echo "compilar: el script unido no carga (rc=$rc)" >&2; exit 1
fi
echo "ok"

echo "== 3/4 recursos en el exe (Wine)"
cp "$BASE" "$TMP/HoodedHelper.exe"
AHK_TIMEOUT=60 "$RUN_AHK" "$HERE/compilar.ahk" "$(winpath "$TMP/HoodedHelper.exe")" "$(winpath "$TMP/plan.txt")"
[ -s "$TMP/HoodedHelper.exe" ] || { echo "compilar: no se generó el exe" >&2; exit 1; }

echo "== 4/4 distribución"
OUT="$DIST/HoodedHelper"
rm -rf "$OUT" "$DIST"/HoodedHelper_v*.zip "$DIST/SHA256SUMS.txt"
mkdir -p "$OUT"
cp "$TMP/HoodedHelper.exe" "$OUT/"
cp "$SRC/$ENTRADA" "$OUT/HoodedHelper.ahk"
for d in lib data builds assets lang; do
  [ -d "$SRC/$d" ] && cp -r "$SRC/$d" "$OUT/"
done
for f in LEEME.md README_EN.md LICENSE config.ini mis_notas.txt mis_notas_en.txt; do
  [ -f "$SRC/$f" ] && cp "$SRC/$f" "$OUT/" || echo "aviso: falta $f"
done
# Validador de builds (Python 3) para quien cree builds con IA
mkdir -p "$OUT/tools" && cp "$SRC/tools/validar_build.py" "$SRC/tools/mobalytics_a_json.py" "$OUT/tools/"
# Nada de estado del usuario ni restos de desarrollo
rm -rf "$OUT/estado" "$OUT/backup"
find "$OUT" \( -name 'errores.txt' -o -name 'zonas_desconocidas.txt' -o -name 'frases_desconocidas.txt' \
  -o -name '*.bak' -o -name '*~' -o -name '.compilar_*' -o -name '__pycache__' \) -prune -exec rm -rf {} +
ZIP="$DIST/HoodedHelper_v$ZIPVER.zip"
( cd "$DIST" && zip -q -r -X "$(basename "$ZIP")" HoodedHelper )
echo "exe:  $OUT/HoodedHelper.exe ($(stat -c %s "$OUT/HoodedHelper.exe") bytes, versión $VERSION)"
echo "zip:  $ZIP ($(stat -c %s "$ZIP") bytes, $(unzip -l "$ZIP" | tail -1 | awk '{print $2}') archivos)"
# Hash del zip para la actualización automática del programa (lib/AutoUpdate.ahk): subir a la release
# el zip Y dist/SHA256SUMS.txt
( cd "$DIST" && sha256sum "$(basename "$ZIP")" > SHA256SUMS.txt )
echo "sums: $DIST/SHA256SUMS.txt"
