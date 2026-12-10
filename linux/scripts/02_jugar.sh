#!/usr/bin/env bash
# Si lo lanzan con `sh script.sh` (dash en Debian/Devuan), se relanza con bash.
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi
# Abre el juego recompilado. Argumentos extra se pasan a `recomp play`
# (p. ej.  ./02_jugar.sh --stats).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

ROM_PATH="${BASE_DIR}/MinishCap.gba"
RECOMP_BIN="${BASE_DIR}/gba-recomp/target/release/recomp"

[[ -f "$ROM_PATH" ]]   || die "no se encontró la ROM en $ROM_PATH"
[[ -x "$RECOMP_BIN" ]] || die "no existe $RECOMP_BIN; ejecuta antes ./01_build_linux.sh"
[[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] \
    || die "no hay sesión gráfica (DISPLAY/WAYLAND_DISPLAY vacíos); ejecútalo desde el escritorio."

# La primera vez `play` traduce y compila la ROM: se limita el paralelismo según la RAM.
export RECOMP_JOBS="${RECOMP_JOBS:-$(default_recomp_jobs)}"

# Sin elogind (posible en Devuan/loc-OS) XDG_RUNTIME_DIR puede no existir; winit
# lo pide para probar Wayland antes de usar X11. Se crea uno temporal privado.
if [[ -z "${XDG_RUNTIME_DIR:-}" || ! -d "${XDG_RUNTIME_DIR:-}" ]]; then
    XDG_RUNTIME_DIR="${TMPDIR:-/tmp}/runtime-$(id -u)"; export XDG_RUNTIME_DIR
    mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
fi

cd "${BASE_DIR}/gba-recomp"
exec "$RECOMP_BIN" play "$ROM_PATH" "$@"
