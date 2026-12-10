#!/usr/bin/env bash
# Si lo lanzan con `sh script.sh` (dash en Debian/Devuan), se relanza con bash.
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi
set -euo pipefail

# --- Configuración de rutas ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"
ROM_PATH="${BASE_DIR}/MinishCap.gba"
EXPECTED_SHA1="b4bd50e4131b027c334547b4524e2dbbd4227130"

TMC_DECOMP_DIR="${BASE_DIR}/zeldaret_tmc"
SYMBOLS_DIR="${BASE_DIR}/symbols"
RECOMP_DIR="${BASE_DIR}/gba-recomp"

check_path_no_spaces
load_cargo_env
ensure_host_tools   # instala lo que falte (apt o pacman) si AUTO_SETUP=1

JOBS="$(nproc 2>/dev/null || echo 1)"
export RECOMP_JOBS="${RECOMP_JOBS:-$(default_recomp_jobs)}"

echo "[1/7] Verificando ROM base..."
if [[ ! -f "$ROM_PATH" ]]; then
    echo "Error: No se encontró la ROM en $ROM_PATH"
    exit 1
fi

ACTUAL_SHA1=$(sha1sum "$ROM_PATH" | cut -d' ' -f1)
if [[ "$ACTUAL_SHA1" != "$EXPECTED_SHA1" ]]; then
    echo "Advertencia: El SHA-1 ($ACTUAL_SHA1) no coincide con la versión USA estándar ($EXPECTED_SHA1)."
    echo "Nota: zeldaret/tmc requiere estrictamente la versión USA para hacer match de símbolos."
fi

echo "[2/7] Compilando zeldaret/tmc para extraer símbolos (tmc.elf y tmc.map)..."
git_clone_pinned "$TMC_REPO" "$TMC_DECOMP_DIR" "$TMC_REV"

cp -u "$ROM_PATH" "${TMC_DECOMP_DIR}/baserom.gba"
ensure_agbcc "$TMC_DECOMP_DIR"   # compila/instala agbcc si falta
cd "$TMC_DECOMP_DIR"

# CMake >= 4 rechaza proyectos con cmake_minimum_required < 3.5 (p. ej. la librería json
# que tmc descarga para sus herramientas). Esta variable le dice que lo acepte igualmente.
# (En CMake 3.x, como el de Debian 11/12, simplemente se ignora.)
export CMAKE_POLICY_VERSION_MINIMUM="${CMAKE_POLICY_VERSION_MINIMUM:-3.5}"

if [[ ! -f "tmc.elf" ]]; then
    # Si un intento anterior falló al configurar CMake, descarta su caché
    [[ -d tools/cmake-build && ! -d tools/bin ]] && rm -rf tools/cmake-build
    make -j"$JOBS"
fi

echo "[3/7] Extrayendo funciones (con modo ARM/Thumb) desde tmc.elf..."
mkdir -p "$SYMBOLS_DIR"
cp -u "${TMC_DECOMP_DIR}/tmc.elf" "$SYMBOLS_DIR/"
# El enlazador de tmc deja el mapa en build/USA/tmc.map (no en la raíz); el mapa es opcional.
for m in "${TMC_DECOMP_DIR}/tmc.map" "${TMC_DECOMP_DIR}"/build/*/tmc.map; do
    [[ -f "$m" ]] && { cp -u "$m" "$SYMBOLS_DIR/tmc.map"; break; }
done

# readelf conserva el bit 0 de la dirección (Thumb); nm lo pierde.
arm-none-eabi-readelf -sW "${SYMBOLS_DIR}/tmc.elf" \
    | python3 "${SCRIPT_DIR}/tools/extract_symbols.py" "$SYMBOLS_DIR"
# Genera: tmc_functions.txt (addr size modo nombre), tmc.sym, tmc_seed.toml

echo "[4/7] Preparando y compilando JRickey/gba-recomp (solo el binario 'recomp')..."
git_clone_pinned "$GBA_RECOMP_REPO" "$RECOMP_DIR" "$GBA_RECOMP_REV"
cd "$RECOMP_DIR"
# -p recomp: solo la CLI/runtime. El lanzador gráfico (eframe) no se usa y exige Rust más nuevo.
cargo build --release -p recomp

RECOMP_BIN="${RECOMP_DIR}/target/release/recomp"
if [[ ! -x "$RECOMP_BIN" ]]; then
    echo "Error: no se encontró el binario del recompilador en $RECOMP_BIN"
    exit 1
fi

echo "[5/7] Recompilando ROM estáticamente (recomp build --ram, con etiquetas de tmc)..."
echo "       (compilando C con RECOMP_JOBS=${RECOMP_JOBS}; súbelo si tienes mucha RAM)"
FUNCS="${SYMBOLS_DIR}/tmc_functions.txt"
LABELS="${SYMBOLS_DIR}/tmc.labels"

# Formato gba-labels v1: "rom <hex sin 0x> a|t" (solo direcciones; los nombres no se usan).
python3 "${SCRIPT_DIR}/tools/make_labels.py" "$FUNCS" "$ROM_PATH" "$LABELS"

# recomp escribe en out/<stem>.so relativo al directorio actual
cd "$RECOMP_DIR"
"$RECOMP_BIN" build "$ROM_PATH" --ram --labels "$LABELS"

echo "[6/7] Verificando la biblioteca generada..."
SO_PATH="${RECOMP_DIR}/out/$(basename "${ROM_PATH%.*}").so"
if [[ ! -f "$SO_PATH" ]]; then
    echo "Error: recomp no generó $SO_PATH"
    exit 1
fi
NSYMS=$(nm -D "$SO_PATH" | wc -l)
echo "       OK: $SO_PATH ($(du -h "$SO_PATH" | cut -f1), ${NSYMS} símbolos exportados)"
if [[ "$NSYMS" -lt 10000 ]]; then
    echo "AVISO: pocos símbolos (${NSYMS}); esperaba decenas de miles. Revisa que las etiquetas cargaron:"
    echo "       debe aparecer 'labels: N rom + 0 iwram entries' con N en los miles."
    [[ "${STRICT:-0}" == "1" ]] && exit 1
fi

echo "[7/7] Importando etiquetas para que 'play' las use en su traducción..."
if "$RECOMP_BIN" labels import "$ROM_PATH" "$LABELS"; then
    "$RECOMP_BIN" labels show "$ROM_PATH" | head -5 || true
else
    echo "AVISO: 'labels import' falló; se copia como ${ROM_PATH}.labels (lo lee recomp junto a la ROM)."
    cp -f "$LABELS" "${ROM_PATH}.labels"
fi

echo "--- Proceso en Linux completado ---"
echo "1. Símbolos:   ${SYMBOLS_DIR}/tmc_functions.txt"
echo "2. Etiquetas:  $LABELS"
echo "3. Biblioteca: $SO_PATH"
echo
echo "Para jugar (la primera vez traduce la ROM y tarda; luego abre al instante):"
echo "  ${SCRIPT_DIR}/02_jugar.sh"
