#!/usr/bin/env bash
# Si lo lanzan con `sh script.sh` (dash en Debian/Devuan), se relanza con bash.
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi
# Prepara el entorno en Linux: paquetes del sistema, Rust, zeldaret/tmc y agbcc.
# Funciona en la familia Debian (Debian, Devuan, loc-OS, Ubuntu, Mint...) y en Arch.
#
#   ./00_setup_linux.sh                  todo
#   ./00_setup_linux.sh --packages-only  solo paquetes del sistema + Rust
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
TMC_DECOMP_DIR="${BASE_DIR}/zeldaret_tmc"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

MODE="${1:-all}"
PKG_MANAGER="$(detect_pkg_manager)"

# --- Familia Debian / Devuan / loc-OS ------------------------------------------
# Nombres válidos en Debian 11 (bullseye), 12 (bookworm) y 13 (trixie) y en sus
# equivalentes Devuan 4 (chimaera), 5 (daedalus) y 6 (excalibur).
APT_PKGS=(
    build-essential git curl ca-certificates cmake python3 python3-pycparser
    libpng-dev pkg-config xz-utils
    gcc-arm-none-eabi binutils-arm-none-eabi libnewlib-arm-none-eabi
    # gba-recomp: audio (cpal), mandos (gilrs), ventana (winit/softbuffer)
    libasound2-dev libudev-dev libx11-dev libxkbcommon-dev
    libxkbcommon-x11-0 libxcursor1 libxrandr2 libxi6
)
# Opcionales: si no se pueden instalar no se detiene el proceso
# (Vulkan para la presentación por GPU; sin él gba-recomp usa el modo por software).
APT_OPTIONAL=(mesa-vulkan-drivers libvulkan1)

# --- Familia Arch ----------------------------------------------------------------
PACMAN_PKGS=(
    base-devel git curl cmake python python-pycparser libpng pkgconf
    arm-none-eabi-binutils arm-none-eabi-gcc arm-none-eabi-newlib
    alsa-lib systemd-libs libx11 libxkbcommon libxkbcommon-x11 libxcursor libxrandr libxi
)
PACMAN_OPTIONAL=(vulkan-icd-loader)

install_packages_apt() {
    log "Detectado $(distro_name) -> se usará apt."
    export DEBIAN_FRONTEND=noninteractive
    as_root apt-get update \
        || warn "apt-get update tuvo errores (¿algún repositorio extra roto?); se intenta instalar igualmente."
    as_root apt-get install -y --no-install-recommends "${APT_PKGS[@]}"
    as_root apt-get install -y --no-install-recommends "${APT_OPTIONAL[@]}" \
        || warn "no se instalaron los paquetes opcionales de Vulkan (${APT_OPTIONAL[*]}); el juego usará render por software."
}

install_packages_pacman() {
    log "Detectado $(distro_name) -> se usará pacman."
    local pkgs=("${PACMAN_PKGS[@]}")
    # No pisar un Rust instalado con rustup: el paquete `rust` de Arch está al día,
    # así que solo se instala si no hay cargo en absoluto.
    load_cargo_env
    command -v cargo >/dev/null 2>&1 || pkgs+=(rust)
    as_root pacman -S --needed --noconfirm "${pkgs[@]}"
    as_root pacman -S --needed --noconfirm "${PACMAN_OPTIONAL[@]}" \
        || warn "no se instaló ${PACMAN_OPTIONAL[*]}"
}

install_packages() {
    case "$PKG_MANAGER" in
        apt)    install_packages_apt ;;
        pacman) install_packages_pacman ;;
        *)
            cat >&2 << 'MSG'
No se reconoce el gestor de paquetes (se soportan apt y pacman).
Instala a mano el equivalente de:
  gcc g++ make git curl cmake python3 pkg-config libpng
  arm-none-eabi-gcc arm-none-eabi-binutils arm-none-eabi-newlib
  alsa (dev), libudev (dev), libx11 (dev), libxkbcommon (dev)
y vuelve a ejecutar con AUTO_SETUP=0.
MSG
            exit 1 ;;
    esac
    install_rust
}

install_tmc_and_agbcc() {
    check_path_no_spaces
    git_clone_pinned "$TMC_REPO" "$TMC_DECOMP_DIR" "$TMC_REV"
    ensure_agbcc "$TMC_DECOMP_DIR"
}

case "$MODE" in
    --packages-only) install_packages ;;
    all|"")          install_packages; install_tmc_and_agbcc ;;
    -h|--help)       sed -n '2,7p' "$0"; exit 0 ;;
    *) die "opción desconocida: $MODE" ;;
esac

log "Listo."
if [[ -f "${CARGO_HOME:-$HOME/.cargo}/env" ]]; then
    log "Nota: Rust quedó en ~/.cargo/bin. Los scripts lo cargan solos; para usar cargo"
    log "      a mano en esta misma terminal ejecuta:  source ~/.cargo/env"
fi
