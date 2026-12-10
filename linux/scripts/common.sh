#!/usr/bin/env bash
# shellcheck disable=SC2034  # variables usadas por los scripts que cargan este archivo
# Funciones compartidas por 00_setup_linux.sh, 01_build_linux.sh y 02_jugar.sh.
# Se carga con `source`; no se ejecuta solo.
# Requiere que el script que lo carga defina SCRIPT_DIR y BASE_DIR.
#
# Distribuciones soportadas:
#   - Familia Debian (apt):  Debian 11/12/13, Devuan 4/5/6, loc-OS, Ubuntu, Mint, MX...
#   - Familia Arch (pacman): Arch, Manjaro, EndeavourOS...

log()  { echo "[setup] $*"; }
warn() { echo "AVISO: $*" >&2; }
die()  { echo "Error: $*" >&2; exit 1; }

# Si es 1, el script 01 lanza 00_setup_linux.sh cuando falta algo (puede pedir contraseña).
AUTO_SETUP="${AUTO_SETUP:-1}"

# ---------------------------------------------------------------------------
# Versiones fijas de los repos externos (probadas). Se pueden cambiar con
# variables de entorno, p. ej.  GBA_RECOMP_REV=main ./01_build_linux.sh
# ---------------------------------------------------------------------------
TMC_REPO="https://github.com/zeldaret/tmc.git"
TMC_REV="${TMC_REV:-beaf1ade00984b666fd625ba0c76686eae75cc69}"
AGBCC_REPO="https://github.com/pret/agbcc.git"
AGBCC_REV="${AGBCC_REV:-da598c1d918402c42c0c0d7128ba14567f3175e9}"
GBA_RECOMP_REPO="https://github.com/JRickey/gba-recomp.git"
GBA_RECOMP_REV="${GBA_RECOMP_REV:-de4edf59b872d887046d6a3b005e2df551b6d44c}"

# Rust mínimo que necesita el crate `recomp` de gba-recomp (edition 2024 en dependencias).
RUST_MIN_VERSION="1.85"

# git_clone_pinned <url> <dir> <rev>: clona el repo en la revisión indicada.
# Si el directorio ya existe no lo toca (respeta clones previos del usuario).
git_clone_pinned() {
    local url="$1" dir="$2" rev="$3"
    [[ -d "$dir" ]] && return 0
    log "Clonando $url ($rev) en $dir ..."
    if [[ "$rev" =~ ^[0-9a-f]{40}$ ]]; then
        # Clon superficial de un commit concreto; si el servidor/git no lo permite,
        # se hace un clon completo y se cambia al commit.
        if ! ( git init -q "$dir" \
               && git -C "$dir" remote add origin "$url" \
               && git -C "$dir" fetch -q --depth 1 origin "$rev" \
               && git -C "$dir" -c advice.detachedHead=false checkout -q FETCH_HEAD ); then
            rm -rf "$dir"
            git clone -q "$url" "$dir"
            git -C "$dir" -c advice.detachedHead=false checkout -q "$rev"
        fi
    else
        git clone -q --depth 1 --branch "$rev" "$url" "$dir"
    fi
}

# ---------------------------------------------------------------------------
# Privilegios: root directo, sudo, o `su` (en Devuan/loc-OS es común no tener sudo)
# ---------------------------------------------------------------------------
as_root() {
    if [[ "$(id -u)" -eq 0 ]]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1 && sudo -v 2>/dev/null; then
        sudo "$@"
    elif command -v su >/dev/null 2>&1; then
        echo "(sudo no disponible para este usuario; se usará 'su', escribe la contraseña de root)"
        su root -c "$(printf '%q ' "$@")"
    else
        die "se necesitan permisos de root para: $*"
    fi
}

# ---------------------------------------------------------------------------
# Detección de gestor de paquetes (por herramienta, no por nombre de distro,
# así funciona en derivadas como loc-OS sin listarlas una por una)
# ---------------------------------------------------------------------------
detect_pkg_manager() {
    if command -v apt-get >/dev/null 2>&1; then echo apt
    elif command -v pacman >/dev/null 2>&1; then echo pacman
    else echo unknown
    fi
}

distro_name() {
    if [[ -r /etc/os-release ]]; then
        ( . /etc/os-release; echo "${PRETTY_NAME:-${NAME:-Linux}}" )
    else
        echo "Linux"
    fi
}

# ---------------------------------------------------------------------------
# Rust / cargo
# ---------------------------------------------------------------------------
# rustup instala en ~/.cargo/bin, pero ese PATH solo se carga en sesiones nuevas.
load_cargo_env() {
    local cargo_home="${CARGO_HOME:-$HOME/.cargo}"
    if [[ -f "$cargo_home/env" ]]; then
        # shellcheck disable=SC1091
        . "$cargo_home/env"
    elif [[ -d "$cargo_home/bin" ]]; then
        case ":$PATH:" in *":$cargo_home/bin:"*) ;; *) PATH="$cargo_home/bin:$PATH" ;; esac
        export PATH
    fi
}

# version_ge A B  ->  0 si A >= B (comparación de versiones tipo 1.85.0)
version_ge() {
    [[ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" == "$2" ]]
}

rust_version() {
    rustc --version 2>/dev/null | awk '{print $2}'
}

rust_ok() {
    command -v cargo >/dev/null 2>&1 && command -v rustc >/dev/null 2>&1 \
        && version_ge "$(rust_version)" "$RUST_MIN_VERSION"
}

install_rust() {
    load_cargo_env
    if rust_ok; then
        log "Rust $(rust_version) ya instalado (mínimo $RUST_MIN_VERSION)."
        return 0
    fi
    if command -v rustup >/dev/null 2>&1; then
        log "Actualizando Rust con rustup..."
        rustup toolchain install stable --profile minimal
        rustup default stable
    else
        # Debian 11 trae rustc 1.48 y Debian 12 trae 1.63: demasiado viejos.
        # rustup instala solo en el HOME del usuario (no necesita root).
        log "Instalando Rust estable con rustup en ~/.cargo (sin root)..."
        command -v curl >/dev/null 2>&1 || die "falta curl para descargar rustup"
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
            | sh -s -- -y --profile minimal --default-toolchain stable
    fi
    load_cargo_env
    rust_ok || die "no se pudo dejar Rust >= $RUST_MIN_VERSION (tienes: $(rust_version))"
    log "Rust $(rust_version) listo."
}

# ---------------------------------------------------------------------------
# Herramientas del host
# ---------------------------------------------------------------------------
HOST_CMDS=(git make cc gcc g++ cmake python3 pkg-config curl nm sha1sum sha256sum
           arm-none-eabi-as arm-none-eabi-ar arm-none-eabi-readelf arm-none-eabi-gcc)
# Bibliotecas de desarrollo que piden los crates de gba-recomp (cpal, gilrs, winit)
HOST_PKGCONFIG=(alsa libudev x11 xkbcommon)

missing_host_cmds() {
    local c
    for c in "${HOST_CMDS[@]}"; do command -v "$c" >/dev/null 2>&1 || echo "$c"; done
    if command -v pkg-config >/dev/null 2>&1; then
        for c in "${HOST_PKGCONFIG[@]}"; do pkg-config --exists "$c" 2>/dev/null || echo "lib:$c"; done
    fi
    load_cargo_env
    rust_ok || echo "rust>=${RUST_MIN_VERSION}"
}

ensure_host_tools() {
    local miss; miss="$(missing_host_cmds | tr '\n' ' ')"
    [[ -z "${miss// /}" ]] && return 0
    echo "Faltan herramientas: $miss"
    if [[ "$AUTO_SETUP" == "1" ]]; then
        log "Ejecutando 00_setup_linux.sh --packages-only ..."
        bash "${SCRIPT_DIR}/00_setup_linux.sh" --packages-only
        load_cargo_env
        miss="$(missing_host_cmds | tr '\n' ' ')"
        [[ -z "${miss// /}" ]] || die "siguen faltando: $miss"
    else
        die "instala las herramientas (./00_setup_linux.sh) o usa AUTO_SETUP=1"
    fi
}

# Las rutas con espacios rompen los Makefiles de tmc y el install.sh de agbcc.
check_path_no_spaces() {
    case "$BASE_DIR" in
        *" "*) die "la ruta del proyecto tiene espacios: '$BASE_DIR'. Muévelo a una ruta sin espacios (p. ej. ~/minishcaprecomp).";;
    esac
}

# ---------------------------------------------------------------------------
# Paralelismo: el compilado del C emitido por recomp usa mucha RAM por proceso.
# Si el usuario no fijó RECOMP_JOBS, se calcula ~1 trabajo por cada 3 GB libres.
# ---------------------------------------------------------------------------
default_recomp_jobs() {
    local cpus mem_kb jobs
    cpus="$(nproc 2>/dev/null || echo 1)"
    mem_kb="$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null)"
    [[ -n "$mem_kb" ]] || mem_kb=$((4 * 1024 * 1024))
    jobs=$(( mem_kb / (3 * 1024 * 1024) ))
    (( jobs < 1 )) && jobs=1
    (( jobs > cpus )) && jobs=$cpus
    echo "$jobs"
}

# ---------------------------------------------------------------------------
# agbcc (compilador de GBA que necesita zeldaret/tmc)
# ---------------------------------------------------------------------------
ensure_agbcc() {
    local tmc="$1"
    [[ -x "${tmc}/tools/agbcc/bin/agbcc" ]] && return 0

    local agbcc_dir="${BASE_DIR}/agbcc"
    log "Instalando agbcc en ${tmc}/tools/agbcc ..."
    git_clone_pinned "$AGBCC_REPO" "$agbcc_dir" "$AGBCC_REV"
    # Se invocan con bash: usan sintaxis de bash (&>) y en Debian/Devuan /bin/sh es dash.
    ( cd "$agbcc_dir" && bash ./build.sh && bash ./install.sh "$tmc" )
    [[ -x "${tmc}/tools/agbcc/bin/agbcc" ]] \
        || die "agbcc no quedó instalado en ${tmc}/tools/agbcc (revisa INSTALL.md de zeldaret/tmc)"
}
