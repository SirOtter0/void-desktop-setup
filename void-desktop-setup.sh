#!/bin/bash
# void-desktop-setup.sh
# Void Linux - Minimal Desktop Setup / Setup Minimalista de Escritorio
#
# Usage / Uso:
#   curl -sL https://raw.githubusercontent.com/SirOtter0/void-desktop-setup/main/void-desktop-setup.sh | sudo bash
#   o bien:
#   git clone https://github.com/SirOtter0/void-desktop-setup.git
#   cd void-desktop-setup
#   sudo ./void-desktop-setup.sh

set -euo pipefail
umask 022 # The login screen does not run as root and must be able to read the files written here.

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

DRY_RUN=false
if [[ "${1:-}" == "--dry-run" ]]; then
    DRY_RUN=true
    shift
fi

if [[ $# -gt 0 ]]; then
    echo -e "${RED}Error: Unknown argument(s): $*${NC}"
    echo -e "${RED}Error: Argumento(s) desconocido(s): $*${NC}"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
TTY_INPUT="${VDS_INPUT_FILE:-/dev/tty}"
TTY_FD=""
OS_RELEASE="${VDS_OS_RELEASE:-/etc/os-release}"
SV_DIR="${VDS_SV_DIR:-/etc/sv}"
SERVICE_DIR="${VDS_SERVICE_DIR:-/var/service}"
NOCTALIA_REPO_CONF="${VDS_XBPS_REPO_CONF:-/etc/xbps.d/10-universalrepository.conf}"
NVIDIA_CONF="${VDS_NVIDIA_MODPROBE_CONF:-/etc/modprobe.d/nvidia-modeset.conf}"
INTEL_CONF="${VDS_INTEL_PROFILE_CONF:-/etc/profile.d/intel-gpu.sh}"
EXAMPLES_DIR="${VDS_EXAMPLES_DIR:-/usr/share/examples}"
APPLICATIONS_DIR="${VDS_APPLICATIONS_DIR:-/usr/share/applications}"
WAYLAND_SESSIONS_DIR="${VDS_WAYLAND_SESSIONS_DIR:-/usr/local/share/wayland-sessions}"
SYSTEM_WAYLAND_SESSIONS_DIR="${VDS_SYSTEM_WAYLAND_SESSIONS_DIR:-/usr/share/wayland-sessions}"
ALSA_CONF_DIR="${VDS_ALSA_CONF_DIR:-/etc/alsa/conf.d}"
ALSA_SHARE_DIR="${VDS_ALSA_SHARE_DIR:-/usr/share/alsa/alsa.conf.d}"
PIPEWIRE_SYSTEM_DIR="${VDS_PIPEWIRE_SYSTEM_DIR:-/etc/pipewire}"
TURNSTILE_CONF="${VDS_TURNSTILE_CONF:-/etc/turnstile/turnstiled.conf}"
XBPS_SYSTEM_REPO_DIR="${VDS_XBPS_SYSTEM_REPO_DIR:-/usr/share/xbps.d}"
GREETD_CONF="${VDS_GREETD_CONF:-/etc/greetd/config.toml}"
BACKGROUND_DIR="${VDS_BACKGROUND_DIR:-/usr/share/backgrounds}"
NOCTALIA_GREETER_DIR="${VDS_NOCTALIA_GREETER_DIR:-/var/lib/noctalia-greeter}"
XORG_CONF_DIR="${VDS_XORG_CONF_DIR:-/etc/X11/xorg.conf.d}"
RC_CONF="${VDS_RC_CONF:-/etc/rc.conf}"

CURRENT_USER=""
CURRENT_HOME=""
GPU=""

# Window managers / Gestores de ventanas
WANTS_NIRI=false
WANTS_SWAY=false
WANTS_UMBRIEL=false
# Environment / Entorno
WANTS_NOCTALIA=false
WANTS_KDE=false
# Greeter / Pantalla de inicio de sesión: noctalia, sddm, tuigreet; empty = none / vacío = ninguna
GREETER=""
WANTS_NETWORKMANAGER=false
ADD_REPO=false
EXISTING_REPO=""
CHOICES=()
NETWORK_CONFLICTS=()
declare -A NETWORK_CONFLICT_TARGETS=()
NETWORKMANAGER_SELECTED=false
GREETER_CONFIGURED=false
GREETER_USER=""
WALLPAPER=""
NVIDIA_DRIVER=""
SESSION_SERVICES=()
AUDIO_AUTOSTART=true

INSTALLED_LOG=()
ENABLED_SERVICES=()
SKIPPED_SERVICES=()

declare -A INSTALLED_PACKAGE_SET=()

have_cmd() {
    command -v "$1" >/dev/null 2>&1
}

log_step() {
    echo -e "${YELLOW}$1${NC}"
}

log_info() {
    echo -e "${BLUE}$1${NC}"
}

log_ok() {
    echo -e "${GREEN}$1${NC}"
}

log_warn() {
    echo -e "${YELLOW}$1${NC}"
}

log_error() {
    echo -e "${RED}$1${NC}"
}

run_cmd() {
    if $DRY_RUN; then
        echo "[dry-run] $*"
        return 0
    fi
    "$@"
}

make_parent_dir() {
    local parent dir
    parent="$(dirname "$1")"
    local new_user_dirs=()
    dir="$parent"
    while [[ -n "$CURRENT_HOME" && "$dir" == "$CURRENT_HOME/"* && ! -e "$dir" && ! -L "$dir" ]]; do
        new_user_dirs+=("$dir")
        dir="$(dirname "$dir")"
    done
    run_cmd mkdir -p "$parent"
    if [[ ${#new_user_dirs[@]} -gt 0 ]]; then
        run_cmd chown "$CURRENT_USER" "${new_user_dirs[@]}"
    fi
}

# Existing files (including dangling symlinks) always belong to the user.
write_file() {
    local target="$1" content
    content="$(cat)"
    if [[ -e "$target" || -L "$target" ]]; then
        if [[ ! -L "$target" && -f "$target" ]] && cmp -s "$target" <(printf '%s\n' "$content"); then
            return 0
        fi
        log_warn "→ Preserving existing configuration / Conservando configuración existente: $target; review manually / revisar manualmente"
        return 0
    fi
    if $DRY_RUN; then
        echo "[dry-run] write $target"
        return 0
    fi
    make_parent_dir "$target"
    printf '%s\n' "$content" > "$target"
    if [[ -n "$CURRENT_HOME" && "$target" == "$CURRENT_HOME/"* ]]; then
        chown "$CURRENT_USER" "$target"
    fi
}

link_if_absent() {
    local source="$1" target="$2" owner="${3:-}"
    if [[ -L "$target" && "$(readlink "$target")" == "$source" ]]; then
        return 0
    fi
    if [[ -e "$target" || -L "$target" ]]; then
        log_warn "→ Preserving existing configuration / Conservando configuración existente: $target; expected $source, review manually"
        return 0
    fi
    if [[ ! -f "$source" && $DRY_RUN == false ]]; then
        log_warn "→ Missing package example $source; skipping $target"
        return 0
    fi
    make_parent_dir "$target"
    run_cmd ln -s "$source" "$target"
    if [[ -n "$owner" ]]; then
        run_cmd chown -h "$owner" "$target"
    fi
}

add_user_group() {
    local group="$1"
    if ! getent group "$group" >/dev/null; then
        log_warn "→ Group $group unavailable; after package installation add $CURRENT_USER manually if needed"
        return 0
    fi
    if [[ " $(id -nG "$CURRENT_USER") " != *" $group "* ]]; then
        run_cmd usermod -aG "$group" "$CURRENT_USER"
    fi
}

service_enabled() {
    [[ -e "$SERVICE_DIR/$1" || -L "$SERVICE_DIR/$1" ]]
}

read_line_from_tty() {
    local __result_var="$1"
    local -n __result_ref="$__result_var"
    if [[ -z "$TTY_FD" ]]; then
        log_error "Error: Interactive input is required and $TTY_INPUT is not readable"
        log_error "Error: Se requiere entrada interactiva y $TTY_INPUT no es legible"
        exit 1
    fi
    # Questions repeat until the answer is valid, so the end of the input must stop here.
    if ! IFS= read -r __result_ref <&"$TTY_FD"; then
        echo ""
        log_error "Error: Input ended before every question was answered"
        log_error "Error: La entrada terminó antes de responder a todas las preguntas"
        exit 1
    fi
}

# Reads option numbers from 1 to $1 into CHOICES. An empty line means none.
ask_numbers() {
    local max="$1" line option
    while true; do
        printf '  > '
        read_line_from_tty line
        read -r -a CHOICES <<< "$line"
        for option in "${CHOICES[@]}"; do
            if [[ "$option" != [1-9] || "$option" -gt "$max" ]]; then
                log_warn "  \"$option\" is not an option, try again / no es una opción, prueba otra vez"
                continue 2
            fi
        done
        return 0
    done
}

# Enter means no. Every question is also in Spanish, so a Spanish yes is valid too.
ask_yes_no() {
    local answer
    while true; do
        printf '  %s (y/N): ' "$1"
        read_line_from_tty answer
        case "${answer,,}" in
            y|yes|s|si|sí) return 0 ;;
            ''|n|no) return 1 ;;
        esac
        log_warn "  \"$answer\": answer y or n / responde y o n"
    done
}

install_packages() {
    local filtered=()
    local pkg

    for pkg in "$@"; do
        if [[ -z "${INSTALLED_PACKAGE_SET[$pkg]:-}" ]]; then
            INSTALLED_PACKAGE_SET["$pkg"]=1
            if ! xbps-query -p pkgver "$pkg" >/dev/null 2>&1; then
                filtered+=("$pkg")
            fi
        fi
    done

    if [[ ${#filtered[@]} -eq 0 ]]; then
        return 0
    fi

    INSTALLED_LOG+=("${filtered[*]}")
    # XBPS asks about unapproved repository keys even with -y, and stdin may be this script.
    run_cmd xbps-install -S -y "${filtered[@]}" <&"$TTY_FD"
}

# `xbps-install -S` succeeds even if a repository is unreachable or lacks this
# architecture, so ask for the packages before an install aborts the whole setup.
packages_available() {
    local pkg
    if $DRY_RUN; then
        return 0
    fi
    for pkg in "$@"; do
        if ! xbps-query -p pkgver "$pkg" >/dev/null 2>&1 && ! xbps-query -R -p pkgver "$pkg" >/dev/null 2>&1; then
            log_warn "→ $pkg unavailable for this architecture/libc/repository / no disponible"
            return 1
        fi
    done
}

enable_service_if_exists() {
    local svc="$1"
    local source_path="$SV_DIR/$svc"
    local link_path="$SERVICE_DIR/$svc"

    if [[ ! -d "$source_path" ]]; then
        SKIPPED_SERVICES+=("$svc")
        return 1
    fi

    if service_enabled "$svc"; then
        if [[ ! -L "$link_path" || "$(readlink -f "$link_path")" != "$(readlink -f "$source_path")" ]]; then
            log_warn "→ Preserving existing service entry $link_path; review manually"
            SKIPPED_SERVICES+=("$svc")
            return 1
        fi
    else
        run_cmd mkdir -p "$SERVICE_DIR" || return 1
        run_cmd ln -s "$source_path" "$link_path" || return 1
    fi

    if [[ -e "$source_path/down" ]]; then
        log_warn "→ $svc has a runit down flag; preserved, start it manually when ready"
    fi
    if [[ " ${ENABLED_SERVICES[*]} " != *" $svc "* ]]; then
        ENABLED_SERVICES+=("$svc")
    fi
    return 0
}

resolve_desktop_user() {
    if [[ -n "${VDS_CURRENT_USER:-}" ]]; then
        CURRENT_USER="$VDS_CURRENT_USER"
    elif [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
        CURRENT_USER="$SUDO_USER"
    elif have_cmd logname; then
        CURRENT_USER="$(logname 2>/dev/null || true)"
    fi

    if [[ -z "$CURRENT_USER" || "$CURRENT_USER" == "root" ]]; then
        if have_cmd who; then
            CURRENT_USER="$(who -m 2>/dev/null | awk '{print $1}' || true)"
        fi
    fi

    if [[ -z "$CURRENT_USER" || "$CURRENT_USER" == "root" ]]; then
        log_error "Error: Could not detect non-root desktop user"
        log_error "Error: No se pudo detectar un usuario de escritorio no-root"
        exit 1
    fi

    if [[ -n "${VDS_CURRENT_HOME:-}" ]]; then
        CURRENT_HOME="$VDS_CURRENT_HOME"
    elif have_cmd getent; then
        CURRENT_HOME="$(getent passwd "$CURRENT_USER" | awk -F: '{print $6}' || true)"
    fi

    if [[ -z "$CURRENT_HOME" ]]; then
        log_error "Error: Could not resolve home directory for $CURRENT_USER"
        log_error "Error: No se pudo resolver el directorio home de $CURRENT_USER"
        exit 1
    fi

    log_ok "User detected / Usuario detectado: $CURRENT_USER"
    log_ok "Home detected / Home detectado: $CURRENT_HOME"
}

has_window_manager() {
    $WANTS_NIRI || $WANTS_SWAY || $WANTS_UMBRIEL
}

has_desktop() {
    has_window_manager || $WANTS_KDE
}

greeter_name() {
    case "$GREETER" in
        noctalia) echo "Noctalia Greeter" ;;
        sddm) echo "SDDM" ;;
        tuigreet) echo "tuigreet" ;;
    esac
}

greeter_service() {
    if [[ "$GREETER" == sddm ]]; then
        echo sddm
    else
        echo greetd
    fi
}

# Prints an enabled login manager, ignoring the service $1.
enabled_login_manager() {
    local svc
    for svc in emptty gdm greetd lemurs lidm lightdm lxdm ly nodm sddm slim xdm; do
        if [[ "$svc" != "${1:-}" ]] && service_enabled "$svc"; then
            echo "$svc"
            return 0
        fi
    done
    return 1
}

# Noctalia, its greeter and Umbriel only exist in UniversalRepository.
needs_universal_repository() {
    $WANTS_NOCTALIA || $WANTS_UMBRIEL || [[ "$GREETER" == noctalia ]]
}

# Drops a choice that cannot be installed; the caller explains why.
drop_choice() {
    if [[ "$1" == "Noctalia Greeter" ]]; then
        [[ "$GREETER" == noctalia ]] || return 0
        GREETER=""
    else
        local -n choice="WANTS_${1^^}"
        $choice || return 0
        choice=false
    fi
    log_warn "→ $1 skipped / omitido"
}

drop_repository_choices() {
    drop_choice Noctalia
    drop_choice Umbriel
    drop_choice "Noctalia Greeter"
}

ask_repository() {
    ADD_REPO=false
    EXISTING_REPO=""
    if ! needs_universal_repository; then
        return 0
    fi

    local conf local_repo_dir
    local_repo_dir="$(dirname "$NOCTALIA_REPO_CONF")"
    for conf in "$local_repo_dir"/*.conf "$XBPS_SYSTEM_REPO_DIR"/*.conf; do
        # XBPS ignores a system config when /etc/xbps.d contains the same filename.
        if [[ "$conf" == "$XBPS_SYSTEM_REPO_DIR/"* && ( -e "$local_repo_dir/${conf##*/}" || -L "$local_repo_dir/${conf##*/}" ) ]]; then
            continue
        fi
        if [[ -f "$conf" ]] && grep -Eq '^[[:space:]]*repository=https://repo\.voiders\.dev(/[^[:space:]#]*)?([[:space:]]*(#.*)?)?$' "$conf"; then
            log_warn "→ Legacy repo.voiders.dev entry found / repositorio antiguo detectado: $conf"
            log_warn "→ Migrate the repository manually before installing Noctalia / migra el repositorio antes de instalar Noctalia"
            drop_repository_choices
            return 0
        fi
        if [[ -f "$conf" ]] && grep -Eq '^[[:space:]]*repository=https://(universalrepo\.pages\.dev|sourceforge\.net/projects/universalrepository/files)/void/?([[:space:]]*(#.*)?)?$' "$conf"; then
            EXISTING_REPO="$conf"
        fi
    done
    if [[ -n "$EXISTING_REPO" ]]; then
        return 0
    fi
    if [[ -e "$NOCTALIA_REPO_CONF" || -L "$NOCTALIA_REPO_CONF" ]]; then
        log_warn "→ Preserving $NOCTALIA_REPO_CONF; configure the repository manually"
        drop_repository_choices
        return 0
    fi

    echo ""
    log_warn "Noctalia, Noctalia Greeter and Umbriel use UniversalRepository (https://universalrepo.pages.dev/void): a third-party repository NOT maintained by Void Linux."
    log_warn "Noctalia, Noctalia Greeter y Umbriel usan UniversalRepository (https://universalrepo.pages.dev/void): repositorio de terceros NO mantenido oficialmente por Void Linux."
    if ask_yes_no "Add this third-party repository? / ¿Añadir este repositorio de terceros?"; then
        ADD_REPO=true
    else
        drop_repository_choices
    fi
}

prepare_repository() {
    log_step "[1/8] Preparing repositories / Preparando repositorios..."
    if ! needs_universal_repository; then
        log_info "→ No extra repository needed / No hace falta ningún repositorio adicional"
        return 0
    fi
    if $ADD_REPO; then
        write_file "$NOCTALIA_REPO_CONF" <<'EOF_REPO'
repository=https://universalrepo.pages.dev/void
EOF_REPO
    fi

    # Goes before any download: XBPS asks here whether to trust a key it does not know yet.
    if run_cmd xbps-install -S <&"$TTY_FD"; then
        if $WANTS_NOCTALIA && ! packages_available noctalia; then
            drop_choice Noctalia
        fi
        if $WANTS_UMBRIEL && ! packages_available umbriel xdg-desktop-portal-umbriel; then
            drop_choice Umbriel
        fi
        if [[ "$GREETER" == noctalia ]] && ! packages_available noctalia-greeter; then
            drop_choice "Noctalia Greeter"
        fi
    elif $ADD_REPO; then
        drop_repository_choices
    else
        log_error "→ XBPS cannot use $EXISTING_REPO; every install fails until its key is accepted or that file is removed"
        log_error "→ XBPS no puede usar $EXISTING_REPO; toda instalación fallará hasta aceptar su clave o eliminar ese archivo"
        exit 1
    fi
    if $WANTS_NOCTALIA && ! has_window_manager; then
        log_warn "→ No window manager left for Noctalia / No queda ningún gestor de ventanas para Noctalia"
        drop_choice Noctalia
    fi

    if $ADD_REPO && ! needs_universal_repository; then
        # Leaving it configured with a declined key would block every later install.
        run_cmd rm -- "$NOCTALIA_REPO_CONF"
        log_warn "→ UniversalRepository not usable; $NOCTALIA_REPO_CONF removed / no utilizable; archivo eliminado"
    fi
    if ! has_desktop; then
        log_error "Error: Umbriel was the only window manager selected; nothing left to install"
        log_error "Error: Umbriel era el único gestor de ventanas elegido; no queda nada que instalar"
        exit 1
    fi
}

require_void_linux() {
    if $DRY_RUN; then
        return 0
    fi
    if [[ ! -r "$OS_RELEASE" ]]; then
        log_error "Error: $OS_RELEASE not found; cannot verify Void Linux"
        log_error "Error: $OS_RELEASE no encontrado; no se puede verificar Void Linux"
        exit 1
    fi
    local os_id
    # Runtime distribution metadata, not a project shell source.
    # shellcheck source=/dev/null
    os_id="$(. "$OS_RELEASE" && echo "${ID:-}")"
    if [[ "$os_id" != "void" ]]; then
        log_error "Error: This script supports Void Linux only"
        log_error "Error: Este script solo soporta Void Linux"
        exit 1
    fi
}

setup_preflight() {
    if [[ "$EUID" -ne 0 ]]; then
        if ! $DRY_RUN || [[ "${VDS_ALLOW_NON_ROOT:-0}" != "1" ]]; then
            log_error "Error: This script must be run as root"
            log_error "Error: Este script debe ejecutarse como root"
            echo "Usage / Uso: sudo ./void-desktop-setup.sh"
            exit 1
        fi
        log_warn "[dry-run] Running non-root test mode / modo de prueba no-root"
    fi

    if [[ ! -r "$TTY_INPUT" ]]; then
        log_error "Error: Interactive mode requires a readable tty source ($TTY_INPUT)"
        log_error "Error: El modo interactivo requiere una fuente tty legible ($TTY_INPUT)"
        exit 1
    fi
    exec {TTY_FD}<"$TTY_INPUT"

    if ! have_cmd xbps-install || ! have_cmd xbps-query; then
        log_error "Error: xbps-install / xbps-query not found"
        log_error "Error: xbps-install / xbps-query no encontrados"
        exit 1
    fi

    require_void_linux

    if ! have_cmd lspci; then
        log_warn "lspci not found, installing pciutils... / lspci no encontrado, instalando pciutils..."
        install_packages pciutils
    fi

    if ! have_cmd lspci; then
        log_warn "lspci is still unavailable; GPU detection will fall back to unknown"
        log_warn "lspci aún no está disponible; la detección de GPU será desconocida"
    fi

    resolve_desktop_user
}

print_header() {
    echo -e "${BLUE}╔════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║        Void Linux - Desktop Setup / Setup              ║${NC}"
    echo -e "${BLUE}║        Minimal Desktop Environment / Escritorio        ║${NC}"
    echo -e "${BLUE}╚════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

detect_gpu() {
    echo ""
    log_step "GPU"

    local gpu_lines=()
    if have_cmd lspci; then
        # Match the PCI class only; "Core3D" sound cards and "3DNAND" SSDs are not GPUs.
        mapfile -t gpu_lines < <(lspci -nn 2>/dev/null | grep -E '^[^[:space:]]+ (VGA compatible|3D|Display) controller' || true)
    fi

    local gpu_count="${#gpu_lines[@]}"
    echo "  GPUs detected / GPUs detectadas: $gpu_count"

    if [[ "$gpu_count" -gt 0 ]]; then
        local line
        for line in "${gpu_lines[@]}"; do
            [[ -n "$line" ]] && echo "    → $line"
        done
    fi

    if [[ "$gpu_count" -eq 0 ]]; then
        log_warn "⚠️  WARNING / ADVERTENCIA: No GPUs detected"
        GPU=""
        return 0
    fi

    local selected_gpu="${gpu_lines[0]}"

    if [[ "$gpu_count" -gt 1 ]]; then
        log_warn "⚠️  Multiple GPUs detected / Múltiples GPUs detectadas"
        echo ""
        echo "  Select primary GPU / Selecciona GPU principal:"
        echo "  1) Dedicated GPU (NVIDIA/AMD) / GPU dedicada"
        echo "  2) Integrated GPU (Intel/AMD) / GPU integrada"
        echo "  3) Both (hybrid/PRIME) / Ambas (híbrido)"

        ask_numbers 3
        while [[ ${#CHOICES[@]} -ne 1 ]]; do
            log_warn "  Choose one number / Elige un número"
            ask_numbers 3
        done

        case "${CHOICES[0]}" in
            1)
                local gpu_line
                for gpu_line in "${gpu_lines[@]}"; do
                    local gpu_lower="${gpu_line,,}"
                    if [[ "$gpu_lower" == *"nvidia"* || "$gpu_lower" =~ (^|[^a-z])(amd|ati)([^a-z]|$) ]]; then
                        selected_gpu="$gpu_line"
                        break
                    fi
                done
                ;;
            2)
                local gpu_line
                for gpu_line in "${gpu_lines[@]}"; do
                    local gpu_lower="${gpu_line,,}"
                    if [[ "$gpu_lower" == *"intel"* ]]; then
                        selected_gpu="$gpu_line"
                        break
                    elif [[ "$gpu_lower" =~ (^|[^a-z])(amd|ati)([^a-z]|$) ]]; then
                        # Keep the last one: AMD processors list their GPU after the dedicated card.
                        selected_gpu="$gpu_line"
                    fi
                done
                ;;
            3)
                selected_gpu="$(printf '%s\n' "${gpu_lines[@]}")"
                ;;
        esac
    fi

    GPU="$selected_gpu"
}

nvidia_driver_for_gpu() {
    local description="${1,,}"
    if [[ "$description" =~ (^|[^a-z0-9])(tu|ga|ad|gh|gb)[0-9]{3}([^0-9]|$) || "$description" =~ geforce[[:space:]]rtx[[:space:]][2-5][0-9]{3} || "$description" =~ geforce[[:space:]]gtx[[:space:]]16[0-9]{2} ]]; then
        echo nvidia
    elif [[ "$description" =~ (^|[^a-z0-9])(gm|gp|gv)[0-9]{3}([^0-9]|$) ]]; then
        echo nvidia580
    elif [[ "$description" =~ (^|[^a-z0-9])gk[0-9]{3}([^0-9]|$) ]]; then
        echo nvidia470
    elif [[ "$description" =~ (^|[^a-z0-9])gf[0-9]{3}([^0-9]|$) ]]; then
        echo nvidia390
    fi
}

install_nvidia_driver() {
    local line branch="" candidate other
    while IFS= read -r line; do
        [[ "${line,,}" == *nvidia* ]] || continue
        candidate="$(nvidia_driver_for_gpu "$line")"
        if [[ -z "$candidate" || ( -n "$branch" && "$branch" != "$candidate" ) ]]; then
            log_warn "→ NVIDIA generation unknown, unsupported or mixed; using Mesa/Nouveau. Review installed NVIDIA blacklists manually."
            install_packages mesa-dri vulkan-loader
            return 0
        fi
        branch="$candidate"
    done <<< "$GPU"

    for other in nvidia nvidia580 nvidia470 nvidia390; do
        if [[ "$other" != "$branch" ]] && xbps-query -p pkgver "$other" >/dev/null 2>&1; then
            log_warn "→ Existing $other conflicts with $branch; preserve it and reconcile drivers manually"
            return 0
        fi
    done

    install_packages void-repo-nonfree
    run_cmd xbps-install -S <&"$TTY_FD"
    if ! $DRY_RUN && ! xbps-query -R -p pkgver "$branch" >/dev/null 2>&1; then
        log_warn "→ $branch unavailable for this architecture/libc/repository; using Mesa/Nouveau. Review NVIDIA blacklists manually."
        install_packages mesa-dri vulkan-loader
        return 0
    fi
    log_info "→ NVIDIA branch / Rama NVIDIA: $branch"
    # nvidia-settings is a binary bundled inside each driver, not a separate package.
    install_packages "$branch" "${branch}-opencl" vulkan-loader
    NVIDIA_DRIVER="$branch"
    if [[ "$branch" != nvidia390 ]]; then
        write_file "$NVIDIA_CONF" <<'EOF_NVIDIA'
options nvidia-drm modeset=1
EOF_NVIDIA
        log_info "  Note: module options only; kernel cmdline is not modified. Existing options are preserved."
    fi
    if [[ "$branch" == nvidia390 || "$branch" == nvidia470 ]]; then
        log_warn "→ Legacy $branch lacks GBM for Niri/Sway/Umbriel; use Nouveau or a compatible X11 session."
    fi
}

install_gpu_drivers() {
    log_step "[2/8] Installing GPU drivers / Instalando drivers de GPU..."

    local gpu_lower="${GPU,,}"
    local recognized=false

    if [[ -z "$gpu_lower" ]]; then
        log_warn "→ No GPU identified, installing basic Mesa drivers / Sin GPU identificada, instalando Mesa básico"
        install_packages mesa-dri vulkan-loader
        return 0
    fi

    if [[ "$gpu_lower" =~ (^|[^a-z])(amd|ati)([^a-z]|$) ]]; then
        log_ok "→ AMD/ATI detected / detectada"
        install_packages mesa-dri vulkan-loader mesa-vulkan-radeon mesa-vaapi linux-firmware-amd
        recognized=true
    fi

    if [[ "$gpu_lower" == *"intel"* ]]; then
        log_ok "→ Intel detected / detectada"

        # Names often omit the generation. iHD starts at Broadwell and skips Cherry Trail (22b0-22b3).
        local pre_ihd_ids='\[8086:(004|01[0-6]|0[4acd][0-2]|0f3|113|22b|2[579ae].|35.|712|a0[01]).\]'
        if [[ "$GPU" =~ $pre_ihd_ids || "$GPU" =~ (^|[[:space:]])HD[[:space:]]Graphics[[:space:]][1-6][0-9][0-9] || "$GPU" =~ (^|[[:space:]])HD[[:space:]]Graphics[[:space:]](2000|3000|4000|5000|510|520|530|540|550|5600|5700|5800|5900|6000|610|620|630|640|650) || "$GPU" =~ (GMA|Iron[[:space:]]Lake|Sandy[[:space:]]Bridge|Ivy[[:space:]]Bridge|Haswell|Broadwell|Skylake) ]]; then
            log_warn "→ Old Intel detected (pre-2018) / Intel antiguo detectado"
            install_packages mesa-dri vulkan-loader mesa-vulkan-intel intel-video-accel linux-firmware-intel libvdpau-va-gl libva-intel-driver
            write_file "$INTEL_CONF" <<'EOF_INTEL_OLD'
# Intel GPU (old / antiguo)
export LIBVA_DRIVER_NAME=i965
export VDPAU_DRIVER=va_gl
EOF_INTEL_OLD
        else
            log_ok "→ Modern Intel detected / Intel moderno detectado"
            install_packages mesa-dri vulkan-loader mesa-vulkan-intel intel-video-accel linux-firmware-intel libvdpau-va-gl intel-media-driver
            write_file "$INTEL_CONF" <<'EOF_INTEL_MODERN'
# Intel GPU (modern / moderno)
export LIBVA_DRIVER_NAME=iHD
export VDPAU_DRIVER=va_gl
EOF_INTEL_MODERN
        fi
        recognized=true
    fi

    if [[ "$gpu_lower" == *"nvidia"* ]]; then
        install_nvidia_driver
        recognized=true
    fi
    if $recognized; then
        return 0
    fi

    log_warn "→ Unknown GPU / GPU desconocida, installing basic drivers"
    install_packages mesa-dri vulkan-loader
}

# Two login managers would fight over the screen, so this question takes a single answer.
ask_greeter() {
    local active other
    echo ""
    log_step "Greeter / Pantalla de inicio de sesión"
    echo "  1) Noctalia Greeter (UniversalRepository)"
    echo "  2) SDDM"
    echo "     Graphical, KDE's usual one; also installs Xorg, which it needs"
    echo "     Gráfico, el habitual de KDE; instala también Xorg, que necesita"
    echo "  3) tuigreet"
    echo "     Text mode, the lightest / En modo texto, el más ligero"
    if active="$(enabled_login_manager)"; then
        echo "  Only one number / Un solo número; Enter = keep $active / conservar $active"
    else
        echo "  Only one number; Enter = none, you log in on the console"
        echo "  Un solo número; Enter = ninguno, inicias sesión en la consola"
    fi

    while true; do
        ask_numbers 3
        if [[ ${#CHOICES[@]} -gt 1 ]]; then
            log_warn "  Choose only one / Elige solo uno"
            continue
        fi
        case "${CHOICES[0]:-}" in
            1) GREETER=noctalia ;;
            2) GREETER=sddm ;;
            3) GREETER=tuigreet ;;
            *) GREETER=""; return 0 ;;
        esac
        # Never disabled from here: stopping it would end the session it started.
        other="$(enabled_login_manager "$(greeter_service)")" || return 0
        log_warn "  $other is already enabled and only one can run. Enter keeps it; to change it,"
        log_warn "  run \"sudo rm $SERVICE_DIR/$other\" on a text console first."
        log_warn "  $other ya está activado y solo puede haber uno. Enter lo conserva; para"
        log_warn "  cambiarlo, ejecuta antes \"sudo rm $SERVICE_DIR/$other\" en una consola de texto."
    done
}

ask_desktops() {
    local option greeter
    while true; do
        WANTS_NIRI=false
        WANTS_SWAY=false
        WANTS_UMBRIEL=false
        WANTS_NOCTALIA=false
        WANTS_KDE=false

        echo ""
        log_step "Window manager / Gestor de ventanas"
        echo "  1) Niri"
        echo "  2) Sway"
        echo "  3) Umbriel (UniversalRepository)"
        log_warn "  KDE Plasma has its own window manager; you choose it in the next question."
        log_warn "  KDE Plasma ya trae su gestor de ventanas; se elige en la siguiente pregunta."
        log_warn "  If you only want KDE, press Enter / Si solo quieres KDE, pulsa Enter"
        echo "  Numbers separated by spaces; Enter = none"
        echo "  Números separados por espacios; Enter = ninguno"
        ask_numbers 3
        for option in "${CHOICES[@]}"; do
            case "$option" in
                1) WANTS_NIRI=true ;;
                2) WANTS_SWAY=true ;;
                3) WANTS_UMBRIEL=true ;;
            esac
        done

        echo ""
        log_step "Environment / Entorno"
        echo "  1) Noctalia (UniversalRepository)"
        echo "     Bar, launcher and panels for those window managers"
        echo "     Barra, lanzador y paneles para esos gestores de ventanas"
        echo "  2) KDE Plasma"
        echo "     Full desktop with its own window manager, as a separate session"
        echo "     Escritorio completo con su propio gestor de ventanas, en una sesión aparte"
        echo "  Numbers separated by spaces; Enter = none"
        echo "  Números separados por espacios; Enter = ninguno"
        ask_numbers 2
        for option in "${CHOICES[@]}"; do
            case "$option" in
                1) WANTS_NOCTALIA=true ;;
                2) WANTS_KDE=true ;;
            esac
        done

        if ! has_window_manager && $WANTS_NOCTALIA; then
            log_warn "→ Noctalia needs a window manager; choose again / Noctalia necesita un gestor de ventanas; elige otra vez"
            continue
        fi
        if ! has_desktop; then
            log_warn "→ Nothing selected; choose again / No has elegido nada; elige otra vez"
            continue
        fi

        while true; do
            ask_greeter
            greeter="$GREETER"
            ask_repository
            if [[ "$GREETER" == "$greeter" ]] || ! has_desktop; then
                break
            fi
            log_warn "→ Choose another greeter / Elige otro greeter"
        done
        if has_desktop; then
            return 0
        fi
        log_warn "→ Nothing left to install without that repository; choose again"
        log_warn "→ Sin ese repositorio no queda nada que instalar; elige otra vez"
    done
}

join_names() {
    local joined="" name
    for name in "$@"; do
        joined+="${joined:+, }$name"
    done
    echo "${joined:-none / ninguno}"
}

confirm_installation() {
    local gpu="" line name
    while IFS= read -r line; do
        # Keep only the name: "00:02.0 VGA compatible controller [0300]: NAME [8086:5917] (rev 07)".
        name="${line#*controller}"
        name="${name#*: }"
        gpu+="${gpu:+ + }${name% \[????:????\]*}"
    done <<< "$GPU"

    local window_managers=() environment=()
    if $WANTS_NIRI; then window_managers+=(Niri); fi
    if $WANTS_SWAY; then window_managers+=(Sway); fi
    if $WANTS_UMBRIEL; then window_managers+=(Umbriel); fi
    if $WANTS_NOCTALIA; then environment+=(Noctalia); fi
    if $WANTS_KDE; then environment+=("KDE Plasma"); fi

    local greeter active
    greeter="$(greeter_name)"
    if [[ -z "$greeter" ]] && active="$(enabled_login_manager)"; then
        greeter="unchanged / sin cambios ($active)"
    fi

    local repository="unchanged / sin cambios" network="unchanged / sin cambios"
    if $ADD_REPO; then
        repository="adds / añade UniversalRepository"
    fi
    if $WANTS_NETWORKMANAGER; then
        network="NetworkManager"
        if [[ ${#NETWORK_CONFLICTS[@]} -gt 0 ]]; then
            network+=" (stops / detiene: ${NETWORK_CONFLICTS[*]})"
        fi
    fi

    echo ""
    log_step "Summary / Resumen"
    printf '  %-40s %s\n' \
        "GPU:" "${gpu:-not detected, basic Mesa drivers / no detectada, Mesa básico}" \
        "Window managers / Gestores de ventanas:" "$(join_names "${window_managers[@]}")" \
        "Environment / Entorno:" "$(join_names "${environment[@]}")" \
        "Greeter:" "${greeter:-none / ninguno}" \
        "Repository / Repositorio:" "$repository" \
        "Network / Red:" "$network"
    echo ""
    if ! ask_yes_no "Start the installation? / ¿Empezar la instalación?"; then
        log_warn "→ Installation cancelled; none of this was installed / Instalación cancelada; no se ha instalado nada de esto"
        exit 1
    fi
    echo ""
}

install_desktops() {
    log_step "[3/8] Installing desktops / Instalando escritorios..."

    configure_session_management
    if $WANTS_NIRI; then
        log_ok "→ Installing Niri"
        install_packages niri
    fi

    if $WANTS_SWAY; then
        log_ok "→ Installing Sway"
        install_packages sway swaybg swaylock
    fi

    if $WANTS_UMBRIEL; then
        log_ok "→ Installing Umbriel"
        install_packages umbriel
    fi

    if $WANTS_NOCTALIA; then
        log_ok "→ Installing Noctalia"
        install_packages noctalia
    fi

    if $WANTS_KDE; then
        log_ok "→ Installing KDE Plasma"
        install_packages kde-plasma
    fi

    if [[ -n "$GREETER" ]]; then
        log_ok "→ Installing $(greeter_name)"
    fi
    case "$GREETER" in
        noctalia) install_packages greetd noctalia-greeter ;;
        sddm) install_packages sddm xorg-minimal ;; # It draws its screen with Xorg.
        tuigreet) install_packages greetd tuigreet ;;
    esac
}

turnstile_rundir_disabled() {
    [[ -f "$TURNSTILE_CONF" && -r "$TURNSTILE_CONF" ]] || return 1
    # Require one unambiguous assignment. turnstile accepts case-sensitive yes/no;
    # inline comments are not boolean values. Never edit the user's configuration.
    awk '
        /^[[:space:]]*#/ { next }
        length($0) > 1022 { uncertain = 1 }
        /^[[:space:]]*manage_rundir[[:space:]]*=/ {
            assignments++
            if ($0 ~ /^[[:space:]]*manage_rundir[[:space:]]*=[[:space:]]*no[[:space:]]*$/)
                disabled++
        }
        END { exit !(assignments == 1 && disabled == 1 && !uncertain) }
    ' "$TURNSTILE_CONF"
}

configure_session_management() {
    local elogind_installed=false elogind_enabled=false
    local seatd_enabled=false turnstile_enabled=false
    if xbps-query -p pkgver elogind >/dev/null 2>&1; then elogind_installed=true; fi
    if service_enabled elogind; then elogind_enabled=true; fi
    if service_enabled seatd; then seatd_enabled=true; fi
    if service_enabled turnstiled; then turnstile_enabled=true; fi
    log_info "→ Session state: elogind installed=$elogind_installed, elogind enabled=$elogind_enabled, seatd enabled=$seatd_enabled, turnstiled enabled=$turnstile_enabled"

    # turnstile can coexist with elogind, but only one should manage the rundir.
    # SDDM's service starts elogind if it is installed, even when it is not enabled.
    if $turnstile_enabled && { $elogind_enabled || $WANTS_KDE || { $elogind_installed && [[ "$GREETER" == sddm ]]; }; }; then
        if turnstile_rundir_disabled; then
            log_info "→ turnstile manage_rundir=no confirmed in $TURNSTILE_CONF; configuration preserved"
        else
            log_warn "→ elogind + turnstile: cannot confirm manage_rundir=no in $TURNSTILE_CONF; runtime directories may conflict."
            log_warn "→ Se conserva la configuración y los servicios; revisa manage_rundir=no manualmente antes de iniciar sesión."
            if ! $elogind_enabled && $WANTS_KDE; then
                log_error "→ KDE needs elogind; enabling it alongside turnstile requires manual reconciliation of manage_rundir before rerunning"
                exit 1
            fi
        fi
    fi

    if ! $elogind_enabled && ! $WANTS_KDE && { $seatd_enabled || $turnstile_enabled; }; then
        # Merely installing elogind does not select it over an existing stack.
        install_packages seatd turnstile
        SESSION_SERVICES=(seatd turnstiled)
        add_user_group _seatd
        add_user_group audio
        add_user_group video
    else
        install_packages elogind wireplumber-elogind
        SESSION_SERVICES=(elogind)
        if $seatd_enabled; then
            log_info "→ Existing seatd preserved; it manages seats separately from turnstile session/runtime management"
            add_user_group _seatd
        fi
    fi
}

configure_pipewire() {
    local config_dir="$CURRENT_HOME/.config"
    local source
    if ! $DRY_RUN && { [[ ! -f "$EXAMPLES_DIR/wireplumber/10-wireplumber.conf" ]] || [[ ! -f "$EXAMPLES_DIR/pipewire/20-pipewire-pulse.conf" ]]; }; then
        AUDIO_AUTOSTART=false
        log_warn "→ Required PipeWire examples missing; reconcile package installation before starting audio"
    fi
    for source in "$PIPEWIRE_SYSTEM_DIR/pipewire.conf" "$config_dir/pipewire/pipewire.conf"; do
        if [[ -e "$source" || -L "$source" ]]; then
            log_warn "→ Custom PipeWire configuration preserved: $source; reconcile startup overrides manually"
        fi
    done
    link_if_absent "$EXAMPLES_DIR/wireplumber/10-wireplumber.conf" "$config_dir/pipewire/pipewire.conf.d/10-wireplumber.conf" "$CURRENT_USER"
    link_if_absent "$EXAMPLES_DIR/pipewire/20-pipewire-pulse.conf" "$config_dir/pipewire/pipewire.conf.d/20-pipewire-pulse.conf" "$CURRENT_USER"
    link_if_absent "$ALSA_SHARE_DIR/50-pipewire.conf" "$ALSA_CONF_DIR/50-pipewire.conf"
    link_if_absent "$ALSA_SHARE_DIR/99-pipewire-default.conf" "$ALSA_CONF_DIR/99-pipewire-default.conf"
    add_user_group bluetooth
    if xbps-query -p pkgver pulseaudio >/dev/null 2>&1; then
        AUDIO_AUTOSTART=false
        log_warn "→ PulseAudio installed: stop/remove pulseaudio manually before starting PipeWire; automatic startup skipped"
    fi
    for source in pipewire wireplumber pipewire-pulse pulseaudio; do
        if service_enabled "$source"; then
            AUDIO_AUTOSTART=false
            log_warn "→ Existing global audio service $source; migrate to user-session audio manually; automatic startup skipped"
        fi
    done
    if $WANTS_KDE && $AUDIO_AUTOSTART; then
        link_if_absent "$APPLICATIONS_DIR/pipewire.desktop" "$config_dir/autostart/pipewire.desktop" "$CURRENT_USER"
    fi
    log_info "→ PipeWire runs as the desktop user with WirePlumber and pipewire-pulse; requires a D-Bus session and XDG_RUNTIME_DIR"
}

configure_portals() {
    local portal_dir="$CURRENT_HOME/.config/xdg-desktop-portal"
    if $WANTS_KDE; then
        install_packages xdg-desktop-portal-kde
    fi
    if $WANTS_SWAY; then
        install_packages xdg-desktop-portal-wlr
        write_file "$portal_dir/sway-portals.conf" <<'EOF_SWAY_PORTALS'
[preferred]
default=gtk;
org.freedesktop.impl.portal.Screenshot=wlr;
org.freedesktop.impl.portal.ScreenCast=wlr;
EOF_SWAY_PORTALS
    fi
    if $WANTS_NIRI; then
        install_packages xdg-desktop-portal-gnome gnome-keyring
        write_file "$portal_dir/niri-portals.conf" <<'EOF_NIRI_PORTALS'
[preferred]
default=gnome;gtk;
org.freedesktop.impl.portal.Access=gtk;
org.freedesktop.impl.portal.Notification=gtk;
org.freedesktop.impl.portal.FileChooser=gtk;
org.freedesktop.impl.portal.Secret=gnome-keyring;
EOF_NIRI_PORTALS
    fi
    if $WANTS_UMBRIEL; then
        # The package ships its own umbriel-portals.conf.
        install_packages xdg-desktop-portal-umbriel
    fi
}

install_essentials() {
    log_step "[4/8] Installing essential utilities / Instalando utilidades esenciales..."
    # A base Void install may have no text fonts, and neither the terminal, the launcher
    # nor Noctalia can draw anything without one.
    install_packages dbus fuzzel kitty dejavu-fonts-ttf pipewire wireplumber alsa-pipewire bluez libspa-bluetooth polkit xdg-desktop-portal xdg-desktop-portal-gtk accountsservice
    configure_pipewire
    configure_portals
    log_ok "→ Essential utilities installed / utilidades instaladas"
}

ask_network() {
    echo ""
    log_step "Network / Red"
    if ! ask_yes_no "Do you want NetworkManager? / ¿Quieres NetworkManager?"; then
        return 0
    fi

    local entry svc
    for entry in "$SERVICE_DIR"/*; do
        [[ -e "$entry" || -L "$entry" ]] || continue
        svc="${entry##*/}"
        case "$svc" in
            dhcpcd|dhcpcd-*|dhclient|dhclient-*|udhcpc|udhcpc-*|wpa_supplicant|wpa_supplicant-*|wicd|connman|connmand|iwd)
                if [[ ! -L "$entry" ]]; then
                    log_warn "→ Custom network service $entry; migrate manually before enabling NetworkManager"
                    return 0
                fi
                NETWORK_CONFLICTS+=("$svc")
                NETWORK_CONFLICT_TARGETS["$svc"]="$(readlink "$entry")"
                ;;
        esac
    done
    if [[ ${#NETWORK_CONFLICTS[@]} -gt 0 ]]; then
        log_warn "→ Conflicting network services / Servicios de red en conflicto: ${NETWORK_CONFLICTS[*]}"
        log_warn "Stopping these services can disconnect this machine (including SSH). NetworkManager may need new connection settings."
        log_warn "Detener estos servicios puede cortar la conexión (incluido SSH). NetworkManager puede necesitar configurar la conexión."
        if ! ask_yes_no "Stop/disable them and migrate to NetworkManager? / ¿Detenerlos y migrar a NetworkManager?"; then
            log_warn "→ Network migration declined / migración rechazada; existing networking preserved"
            return 0
        fi
    fi
    WANTS_NETWORKMANAGER=true
}

configure_network() {
    log_step "[5/8] Network configuration / Configurando red..."
    if ! $WANTS_NETWORKMANAGER; then
        log_info "→ NetworkManager skipped / omitido"
        return 0
    fi

    # Finish downloads before stopping the current connection.
    install_packages NetworkManager network-manager-applet
    add_user_group network
    if [[ ! -d "$SV_DIR/NetworkManager" ]] || { service_enabled NetworkManager && [[ ! -L "$SERVICE_DIR/NetworkManager" || "$(readlink -f "$SERVICE_DIR/NetworkManager")" != "$(readlink -f "$SV_DIR/NetworkManager")" ]]; }; then
        log_warn "→ NetworkManager service missing/custom; existing networking preserved"
        return 0
    fi
    if [[ -e "$SV_DIR/NetworkManager/down" || -e "$SV_DIR/dbus/down" ]]; then
        log_warn "→ NetworkManager/D-Bus has a runit down flag; existing networking preserved, reconcile manually"
        return 0
    fi
    if ! enable_service_if_exists dbus; then
        log_warn "→ D-Bus unavailable; existing networking preserved"
        return 0
    fi
    local stopped=() previous
    for svc in "${NETWORK_CONFLICTS[@]}"; do
        if ! run_cmd sv down "$SERVICE_DIR/$svc"; then
            log_error "→ Failed to stop $svc; preserving links and restarting previously stopped services"
            for previous in "${stopped[@]}"; do
                run_cmd sv up "$SERVICE_DIR/$previous" || log_warn "→ Failed to restart $previous; restore networking manually"
            done
            return 1
        fi
        stopped+=("$svc")
    done
    for svc in "${NETWORK_CONFLICTS[@]}"; do
        run_cmd rm -- "$SERVICE_DIR/$svc"
    done
    if enable_service_if_exists NetworkManager; then
        NETWORKMANAGER_SELECTED=true
        log_ok "→ NetworkManager enabled / activado"
    else
        log_error "→ Could not enable NetworkManager; restoring previous network service links"
        for svc in "${NETWORK_CONFLICTS[@]}"; do
            if ! service_enabled "$svc"; then
                run_cmd ln -s "${NETWORK_CONFLICT_TARGETS[$svc]}" "$SERVICE_DIR/$svc" || log_warn "→ Restore $svc manually"
            fi
            run_cmd sv up "$SERVICE_DIR/$svc" || log_warn "→ Failed to restart $svc; restore networking manually"
        done
        return 1
    fi
}

enable_core_services() {
    log_step "[7/8] Enabling services / Activando servicios..."

    local services=(dbus "${SESSION_SERVICES[@]}" bluetoothd)

    if $GREETER_CONFIGURED; then
        services+=("$(greeter_service)")
    fi

    # Audio daemons belong to the user session, never global runit services.
    services+=(accounts-daemon)

    local svc
    for svc in "${services[@]}"; do
        enable_service_if_exists "$svc" || true
    done

    if [[ ${#ENABLED_SERVICES[@]} -gt 0 ]]; then
        log_ok "→ Enabled services / Servicios activados: ${ENABLED_SERVICES[*]}"
    else
        log_warn "→ No services enabled"
    fi

    if [[ ${#SKIPPED_SERVICES[@]} -gt 0 ]]; then
        log_warn "→ Missing services skipped / Servicios omitidos por falta: ${SKIPPED_SERVICES[*]}"
    fi
}

is_stock_greetd_config() {
    [[ -f "$GREETD_CONF" && ! -L "$GREETD_CONF" ]] || return 1
    awk '
        /^[[:space:]]*(#|$)/ { next }
        /^[[:space:]]*\[terminal\][[:space:]]*$/ { section = "terminal"; next }
        /^[[:space:]]*\[default_session\][[:space:]]*$/ { section = "session"; next }
        section == "terminal" && /^[[:space:]]*vt[[:space:]]*=[[:space:]]*([0-9]+|"(next|current)")[[:space:]]*$/ { next }
        section == "session" && /^[[:space:]]*command[[:space:]]*=[[:space:]]*"agreety --cmd \/bin\/sh"[[:space:]]*$/ { command++; next }
        section == "session" && /^[[:space:]]*user[[:space:]]*=[[:space:]]*"_greeter"[[:space:]]*$/ { user++; next }
        { unexpected = 1 }
        END { exit !(command == 1 && user == 1 && !unexpected) }
    ' "$GREETD_CONF"
}

# Prints the command greetd starts, if it runs as the user $1.
greetd_command() {
    [[ -f "$GREETD_CONF" && ! -L "$GREETD_CONF" ]] || return 1
    awk -v expected_user="$1" '
        /^[[:space:]]*\[/ { section = $0; next }
        section ~ /^[[:space:]]*\[default_session\]/ && /^[[:space:]]*(command|user)[[:space:]]*=/ {
            key = $0; sub(/[[:space:]]*=.*/, "", key); gsub(/[[:space:]]/, "", key)
            value = $0; sub(/^[^=]*=[[:space:]]*"/, "", value); sub(/"[[:space:]]*$/, "", value)
            if (key == "command") { command = value; command_count++ }
            if (key == "user") { user = value; user_count++ }
        }
        END {
            if (command_count != 1 || user_count != 1 || user != expected_user) exit 1
            print command
        }
    ' "$GREETD_CONF"
}

# What this script tells greetd to run for each greeter.
greeter_command() {
    case "$1" in
        noctalia)
            command -v noctalia-greeter-session || echo /usr/bin/noctalia-greeter-session
            ;;
        tuigreet)
            # tuigreet lists a session once per directory, so it only gets the packaged ones,
            # and it starts their D-Bus bus itself. Its default "shutdown" needs root.
            echo "/usr/bin/tuigreet --time --remember --remember-user-session --asterisks --sessions $SYSTEM_WAYLAND_SESSIONS_DIR --session-wrapper dbus-run-session --power-shutdown 'loginctl poweroff' --power-reboot 'loginctl reboot'"
            ;;
    esac
}

# Makes greetd start the chosen greeter, without replacing anything written by hand.
configure_greetd() {
    local wanted current current_program program vt content=""
    local backup="${GREETD_CONF}.void-desktop-setup.bak"
    wanted="$(greeter_command "$GREETER")"
    program="${wanted%% *}"

    # The greetd package creates _greeter.
    if $DRY_RUN || getent passwd _greeter >/dev/null 2>&1; then
        GREETER_USER=_greeter
    elif getent passwd greeter >/dev/null 2>&1; then
        GREETER_USER=greeter
    else
        log_warn "→ No greetd session user found; configure $(greeter_name) manually"
        return 0
    fi

    # Keep an existing vt. The default is Void's: agetty already owns tty1-6.
    vt="$(awk -F'[=#]' '/^[[:space:]]*vt[[:space:]]*=/ { gsub(/[[:space:]]/, "", $2); print $2; exit }' "$GREETD_CONF" 2>/dev/null || true)"
    vt="${vt:-7}"

    current="$(greetd_command "$GREETER_USER" || true)"
    current_program="${current%% *}"
    if [[ "${current_program##*/}" == "${program##*/}" ]]; then
        log_info "→ greetd already starts $(greeter_name); configuration preserved / greetd ya lo arranca; se conserva la configuración"
    elif is_stock_greetd_config || [[ ! -e "$GREETD_CONF" && ! -L "$GREETD_CONF" ]]; then
        if [[ -e "$GREETD_CONF" ]]; then
            if [[ -e "$backup" || -L "$backup" ]]; then
                log_warn "→ Existing greetd backup $backup; preserving $GREETD_CONF for manual review"
                return 0
            fi
            run_cmd cp -p -- "$GREETD_CONF" "$backup"
        fi
        content="$(printf '[terminal]\nvt = %s\n\n[default_session]\ncommand = "%s"\nuser = "%s"' "$vt" "$wanted" "$GREETER_USER")"
    elif [[ "$current" == "$(greeter_command noctalia)" || "$current" == "$(greeter_command tuigreet)" ]]; then
        # An earlier run chose the other greeter: only its command changes.
        content="$(awk -v wanted="$wanted" '
            /^[[:space:]]*\[/ { section = $0 }
            section ~ /^[[:space:]]*\[default_session\]/ && /^[[:space:]]*command[[:space:]]*=/ { print "command = \"" wanted "\""; next }
            { print }
        ' "$GREETD_CONF")"
    else
        log_warn "→ Existing greetd configuration preserved; point its default session at $program (user $GREETER_USER) manually"
        return 0
    fi

    if [[ -n "$content" ]]; then
        if $DRY_RUN; then
            echo "[dry-run] write $GREETD_CONF"
        else
            make_parent_dir "$GREETD_CONF"
            printf '%s\n' "$content" > "$GREETD_CONF"
        fi
    fi

    if service_enabled "agetty-tty$vt"; then
        log_warn "→ greetd shares tty$vt with agetty-tty$vt; set vt = 7 in $GREETD_CONF or disable agetty-tty$vt"
        log_warn "→ greetd comparte tty$vt con agetty-tty$vt; pon vt = 7 en $GREETD_CONF o desactiva agetty-tty$vt"
    fi
    GREETER_CONFIGURED=true
}

configure_noctalia_wallpaper() {
    local wallpaper_path="$1" config_dir="$CURRENT_HOME/.config/noctalia"
    local existing
    # Noctalia's GUI state overrides hand-written TOML. Seed a fresh profile only.
    for existing in "$config_dir"/*.toml "$config_dir/settings.json" \
        "$CURRENT_HOME/.local/state/noctalia/settings.toml"; do
        if [[ -e "$existing" || -L "$existing" ]]; then
            log_info "→ Existing Noctalia profile preserved; choose the bundled wallpaper manually: $wallpaper_path"
            return 0
        fi
    done
    local escaped_path="${wallpaper_path//\\/\\\\}"
    escaped_path="${escaped_path//\"/\\\"}"
    write_file "$config_dir/00-void-desktop-setup.toml" <<EOF_WALLPAPER
[wallpaper]
enabled = true
fill_mode = "crop"

[wallpaper.default]
path = "$escaped_path"
EOF_WALLPAPER
}

is_setup_greeter_config() {
    local target="$1"
    [[ -f "$target" && ! -L "$target" ]] || return 1
    # Only comments (package default) or our old minimal wallpaper configuration.
    # Any other setting belongs to the administrator and must remain untouched.
    awk '
        /^[[:space:]]*(#|$)/ { next }
        /^[[:space:]]*\[appearance\][[:space:]]*$/ { section = "appearance"; next }
        /^[[:space:]]*\[appearance.wallpaper\][[:space:]]*$/ { section = "wallpaper"; next }
        section == "appearance" && /^[[:space:]]*scheme[[:space:]]*=[[:space:]]*"Synced"[[:space:]]*$/ { next }
        section == "appearance" && /^[[:space:]]*theme_mode[[:space:]]*=[[:space:]]*"dark"[[:space:]]*$/ { next }
        section == "wallpaper" && /^[[:space:]]*path[[:space:]]*=[[:space:]]*"\/usr\/share\/backgrounds\/void-desktop-setup-default.jpg"[[:space:]]*$/ { next }
        section == "wallpaper" && /^[[:space:]]*fill_mode[[:space:]]*=[[:space:]]*"(cover|crop)"[[:space:]]*$/ { next }
        { unexpected = 1 }
        END { exit unexpected }
    ' "$target"
}

# Noctalia and its greeter share the bundled wallpaper.
install_wallpaper() {
    local wallpaper_path="$BACKGROUND_DIR/void-desktop-setup-default.jpg"
    if [[ -f "$SCRIPT_DIR/void-desktop-setup-default.jpg" ]]; then
        if [[ -e "$wallpaper_path" || -L "$wallpaper_path" ]]; then
            if ! cmp -s "$SCRIPT_DIR/void-desktop-setup-default.jpg" "$wallpaper_path"; then
                log_warn "→ Preserving existing wallpaper: $wallpaper_path"
            fi
        else
            run_cmd mkdir -p "$BACKGROUND_DIR"
            run_cmd cp "$SCRIPT_DIR/void-desktop-setup-default.jpg" "$wallpaper_path"
        fi
    else
        log_warn "→ Local wallpaper not found; skipping copy / wallpaper local no encontrado"
    fi

    if [[ -f "$wallpaper_path" ]] || { $DRY_RUN && [[ -f "$SCRIPT_DIR/void-desktop-setup-default.jpg" ]]; }; then
        WALLPAPER="$wallpaper_path"
    fi
}

configure_noctalia_greeter() {
    if ! $DRY_RUN && ! have_cmd noctalia-greeter-session; then
        log_warn "→ noctalia-greeter-session not found; greetd integration skipped"
        return 0
    fi
    configure_greetd
    if ! $GREETER_CONFIGURED; then
        return 0
    fi

    if [[ ! -d "$NOCTALIA_GREETER_DIR" ]]; then
        run_cmd mkdir -p "$NOCTALIA_GREETER_DIR"
        run_cmd chown "$GREETER_USER:" "$NOCTALIA_GREETER_DIR"
        run_cmd chmod 0750 "$NOCTALIA_GREETER_DIR"
    fi
    local greeter_config="$NOCTALIA_GREETER_DIR/greeter.toml"
    local write_greeter=false
    if [[ ! -e "$greeter_config" && ! -L "$greeter_config" ]]; then
        write_greeter=true
    elif is_setup_greeter_config "$greeter_config"; then
        local backup="${greeter_config}.void-desktop-setup.bak"
        if [[ ! -e "$backup" && ! -L "$backup" ]]; then
            run_cmd cp -p -- "$greeter_config" "$backup"
            write_greeter=true
        else
            log_warn "→ Existing greeter backup found; review wallpaper configuration manually: $greeter_config"
        fi
    else
        log_info "→ Existing Noctalia Greeter settings preserved: $greeter_config"
    fi
    if $write_greeter; then
        local greeter_content
        greeter_content="$(cat <<'EOF_GREETER'
[appearance]
scheme = "Synced"
theme_mode = "dark"

# Greeter 1.2.1 requires a complete Synced palette to display a wallpaper.
[appearance.palette]
primary = "#fff59b"
on_primary = "#0e0e43"
secondary = "#a9aefe"
on_secondary = "#0e0e43"
tertiary = "#9BFECE"
on_tertiary = "#0e0e43"
error = "#FD4663"
on_error = "#0e0e43"
surface = "#070722"
on_surface = "#f3edf7"
surface_variant = "#11112d"
on_surface_variant = "#7c80b4"
outline = "#21215F"
shadow = "#070722"
hover = "#9BFECE"
on_hover = "#0e0e43"
EOF_GREETER
        )"
        if [[ -n "$WALLPAPER" ]]; then
            local escaped_path="${WALLPAPER//\\/\\\\}"
            escaped_path="${escaped_path//\"/\\\"}"
            greeter_content+=$'\n\n[appearance.wallpaper]\n'
            greeter_content+="path = \"$escaped_path\""$'\nfill_mode = "crop"'
        fi
        if $DRY_RUN; then
            echo "[dry-run] write $greeter_config"
        else
            printf '%s\n' "$greeter_content" > "$greeter_config"
        fi
        run_cmd chown "$GREETER_USER:" "$greeter_config"
        run_cmd chmod 0640 "$greeter_config"
    fi
}

# A user bus is not created by elogind or greetd's system service. Umbriel and
# Plasma start their own.
add_session_bus() {
    local name="$1" command="$2"
    local packaged="$SYSTEM_WAYLAND_SESSIONS_DIR/$name.desktop"
    local local_entry="$WAYLAND_SESSIONS_DIR/$name.desktop"
    if [[ -e "$local_entry" || -L "$local_entry" ]]; then
        log_info "→ Existing local ${name^} session preserved: $local_entry"
        return 0
    fi
    if $DRY_RUN && [[ ! -e "$packaged" && ! -L "$packaged" ]]; then
        echo "[dry-run] write $local_entry" # Its package is not installed yet.
        return 0
    fi
    # Override only the stock command, retaining all other desktop entry fields.
    if [[ ! -r "$packaged" ]] ||
       [[ "$(grep -c '^Exec=' "$packaged" || true)" != 1 ]] ||
       ! grep -Eq "^Exec=(/usr/bin/)?$command\$" "$packaged"; then
        log_warn "→ Custom or missing ${name^} session preserved; ensure a user D-Bus session manually"
        return 0
    fi
    write_file "$local_entry" < <(sed -E "s@^Exec=(/usr/bin/)?$command\$@Exec=dbus-run-session /usr/bin/$command@" "$packaged")
    log_info "→ ${name^} login session starts with a user D-Bus bus"
}

# The same layout as the new Niri and Umbriel configurations.
configure_greeter_keyboard() {
    local conf="$XORG_CONF_DIR/00-keyboard.conf" existing keymap
    if [[ "$GREETER" == tuigreet ]]; then
        # It types with the console keyboard. Changing that one would affect every console.
        keymap="$(sed -n "s/^[[:space:]]*KEYMAP=[\"']\{0,1\}\([^\"'#[:space:]]*\).*/\1/p" "$RC_CONF" 2>/dev/null | tail -n 1 || true)"
        if [[ -z "$keymap" || "$keymap" == us ]]; then
            log_info "→ tuigreet uses the console keyboard, now the US one; for Spanish, set KEYMAP=es in $RC_CONF and reboot"
            log_info "→ tuigreet usa el teclado de la consola, ahora el estadounidense; para el español, pon KEYMAP=es en $RC_CONF y reinicia"
        fi
        return 0
    fi

    # SDDM's Xorg and Noctalia Greeter read the same files. Xorg ignores case and underscores in option names.
    existing="$(grep -Eils '^[[:space:]]*option[[:space:]]+"xkb_?layout"' "${XORG_CONF_DIR%.d}" "$XORG_CONF_DIR"/*.conf | head -n 1 || true)"
    if [[ -n "$existing" ]]; then
        log_info "→ Keyboard layout preserved / se conserva el teclado de $existing"
        return 0
    fi
    if [[ ! -e "$conf" && ! -L "$conf" ]]; then
        log_info "→ Spanish keyboard for the login screen / teclado español en la pantalla de inicio de sesión: $conf"
    fi
    write_file "$conf" <<'EOF_KEYBOARD'
Section "InputClass"
    Identifier "keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "es"
EndSection
EOF_KEYBOARD
}

configure_login() {
    log_step "[6/8] Configuring login / Configurando el inicio de sesión..."
    if $WANTS_NOCTALIA || [[ "$GREETER" == noctalia ]]; then
        install_wallpaper
    fi
    if $WANTS_NOCTALIA && [[ -n "$WALLPAPER" ]]; then
        configure_noctalia_wallpaper "$WALLPAPER"
    fi

    case "$GREETER" in
        noctalia) configure_noctalia_greeter ;;
        sddm) GREETER_CONFIGURED=true ;; # Its default settings already list every session.
        tuigreet) configure_greetd ;;
    esac
    if $GREETER_CONFIGURED; then
        configure_greeter_keyboard
        log_ok "→ $(greeter_name) configured / configurado"
    fi

    # Also without a greeter, so that one added later starts these sessions correctly.
    if $WANTS_NIRI; then
        add_session_bus niri "niri --session"
    fi
    if $WANTS_SWAY; then
        add_session_bus sway sway
    fi
}

append_session_startup() {
    if $DRY_RUN; then
        echo "[dry-run] startup in $1: $2"
    else
        printf '\n%s\n' "$2" >> "$1"
    fi
}

# Existing configurations are never edited, so say what they need to start Noctalia.
explain_noctalia_startup() {
    local file="$1"
    shift
    if $WANTS_NOCTALIA && ! grep -qs noctalia "$file"; then
        log_warn "→ $file does not mention Noctalia. To start it with the session, set:"
        log_warn "→ $file no menciona Noctalia. Para arrancarlo con la sesión, pon:"
        printf '    %s\n' "$@"
    fi
}

configure_shell_files() {
    log_step "[8/8] Creating shell configurations / Creando configuraciones de shell..."

    if $WANTS_NIRI && have_cmd niri; then
        local niri_dir="$CURRENT_HOME/.config/niri"
        local niri_cfg="$niri_dir/config.kdl"
        if [[ -e "$niri_cfg" || -L "$niri_cfg" ]]; then
            log_warn "→ Preserving existing Niri configuration: $niri_cfg; ensure user-session PipeWire startup manually"
            explain_noctalia_startup "$niri_cfg" 'spawn-at-startup "noctalia" "--daemon"'
        else
            if $WANTS_NOCTALIA && have_cmd noctalia; then
                write_file "$niri_cfg" <<'EOF_NIRI_QS'
// Niri - Minimal default config
environment {
    XCURSOR_SIZE "24"
}

spawn-at-startup "noctalia" "--daemon"

input {
    keyboard {
        xkb {
            layout "es"
        }
    }
}

binds {
    Mod+Return { spawn "kitty"; }
    Mod+Q { close-window; }
    Mod+Shift+E { spawn "fuzzel"; }
}
EOF_NIRI_QS
            else
                write_file "$niri_cfg" <<'EOF_NIRI'
// Niri - Minimal default config
environment {
    XCURSOR_SIZE "24"
}

input {
    keyboard {
        xkb {
            layout "es"
        }
    }
}

binds {
    Mod+Return { spawn "kitty"; }
    Mod+Q { close-window; }
    Mod+Shift+E { spawn "fuzzel"; }
}
EOF_NIRI
                log_info "→ Niri config created without Noctalia auto-start (not selected or binary unavailable)"
                log_info "→ Configuración Niri creada sin auto-inicio Noctalia (no elegido o binario no disponible)"
            fi

            if $AUDIO_AUTOSTART; then
                append_session_startup "$niri_cfg" 'spawn-at-startup "pipewire"'
            fi
        fi
    fi

    if $WANTS_SWAY; then
        local sway_cfg="$CURRENT_HOME/.config/sway/config"
        if [[ -e "$sway_cfg" || -L "$sway_cfg" ]]; then
            log_warn "→ Preserving existing Sway configuration: $sway_cfg; ensure user-session PipeWire and D-Bus environment import manually"
            explain_noctalia_startup "$sway_cfg" 'exec noctalia' 'bar bar-0 mode invisible'
        else
            write_file "$sway_cfg" <<'EOF_SWAY'
include /etc/sway/config
# The default config expects foot and wmenu; use the terminal and launcher installed here.
bindsym --no-warn $mod+Return exec kitty
bindsym --no-warn $mod+d exec fuzzel
exec dbus-update-activation-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=sway
EOF_SWAY
            if $AUDIO_AUTOSTART; then
                append_session_startup "$sway_cfg" 'exec pipewire'
            fi
            if $WANTS_NOCTALIA; then
                # Noctalia draws its own bar; hide the one defined in /etc/sway/config.
                append_session_startup "$sway_cfg" $'exec noctalia\nbar bar-0 mode invisible'
            fi
        fi
    fi

    if $WANTS_UMBRIEL; then
        local umbriel_cfg="$CURRENT_HOME/.config/umbriel/config.toml"
        local umbriel_autostart=""
        if $AUDIO_AUTOSTART; then
            umbriel_autostart='"pipewire"'
        fi
        if $WANTS_NOCTALIA; then
            umbriel_autostart+="${umbriel_autostart:+, }\"noctalia\""
        fi
        if [[ -e "$umbriel_cfg" || -L "$umbriel_cfg" ]]; then
            log_warn "→ Preserving existing Umbriel configuration: $umbriel_cfg; ensure user-session PipeWire startup manually"
            explain_noctalia_startup "$umbriel_cfg" "autostart = [$umbriel_autostart] # in / en [general]"
        else
            local umbriel_keys=""
            if ! $WANTS_NOCTALIA; then
                umbriel_keys='
# The packaged launcher and volume keys need Noctalia.
"Mod" = "spawn fuzzel"
"XF86AudioRaiseVolume" = { action = "spawn wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+", allow_when_locked = true }
"XF86AudioLowerVolume" = { action = "spawn wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", allow_when_locked = true }
"XF86AudioMute" = { action = "spawn wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", allow_when_locked = true, repeat = false }'
            fi
            write_file "$umbriel_cfg" <<EOF_UMBRIEL
# Umbriel - Minimal default config
# The packaged settings are applied first; anything set here takes precedence.
[include]
files = ["/usr/share/umbriel/config.toml"]

[general]
autostart = [$umbriel_autostart]

[input.keyboard]
layout = "es"

[keybinds]
"Mod+Shift+E" = { action = "spawn fuzzel", repeat = false }$umbriel_keys
EOF_UMBRIEL
        fi
    fi
}

print_summary() {
    echo ""
    echo -e "${GREEN}╔════════════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║          ✅ Setup completed successfully!              ║${NC}"
    echo -e "${GREEN}║          ✅ Setup completado exitosamente!             ║${NC}"
    echo -e "${GREEN}╚════════════════════════════════════════════════════════╝${NC}"
    echo ""

    echo -e "${BLUE}Features included / Características incluidas:${NC}"
    echo "  ✓ GPU driver step completed / Paso de drivers completado; review warnings / revisar advertencias"

    local selected=" selected / seleccionado"
    if $WANTS_NOCTALIA; then
        selected=" + Noctalia selected / seleccionados"
    fi
    if $WANTS_NIRI; then
        echo "  ✓ Niri$selected"
    fi
    if $WANTS_SWAY; then
        echo "  ✓ Sway$selected"
    fi
    if $WANTS_UMBRIEL; then
        echo "  ✓ Umbriel$selected"
    fi

    if $WANTS_KDE; then
        echo "  ✓ KDE Plasma selected / KDE Plasma seleccionado"
    fi

    if $GREETER_CONFIGURED; then
        echo "  ✓ $(greeter_name) configured / configurado"
    elif [[ -n "$GREETER" ]]; then
        echo "  ⚠ $(greeter_name) is installed but not active; review the warnings above"
        echo "  ⚠ $(greeter_name) está instalado pero no activo; revisa los avisos anteriores"
    fi

    if [[ -n "$NVIDIA_DRIVER" && "$NVIDIA_DRIVER" != nvidia390 ]]; then
        echo "  ✓ NVIDIA branch selected / Rama NVIDIA seleccionada: $NVIDIA_DRIVER"
        echo "  Review preserved module options / Revisa las opciones de módulo conservadas"
    fi

    if [[ ${#ENABLED_SERVICES[@]} -gt 0 ]]; then
        echo "  ✓ Services enabled: ${ENABLED_SERVICES[*]}"
    fi

    if $NETWORKMANAGER_SELECTED; then
        echo "  ✓ NetworkManager selected; conflicting runit services disabled only with consent"
    fi
    if [[ ${#SKIPPED_SERVICES[@]} -gt 0 ]]; then
        echo "  ⚠ Services skipped (missing): ${SKIPPED_SERVICES[*]}"
    fi

    echo ""
    echo -e "${YELLOW}Next steps / Próximos pasos:${NC}"
    echo "  1. Reboot: sudo reboot"

    echo "  Audio: wpctl status; pactl info (pulseaudio-utils). Review warnings about preserved configurations."
    local login key=""
    if $GREETER_CONFIGURED; then
        login="$(greeter_name)"
        if [[ "$GREETER" == tuigreet ]]; then key=" (F3)"; fi
    else
        login="$(enabled_login_manager || true)"
    fi
    if [[ -n "$login" ]]; then
        echo "  2. Log in at $login and choose the session$key"
        echo "     Inicia sesión en $login y elige la sesión$key"
    else
        echo "  2. Log in on the console and start a session with:"
        echo "     Inicia sesión en la consola y arranca una sesión con:"
        if $WANTS_NIRI; then echo "       dbus-run-session niri --session"; fi
        if $WANTS_SWAY; then echo "       dbus-run-session sway"; fi
        if $WANTS_UMBRIEL; then echo "       start-umbriel"; fi
        if $WANTS_KDE; then echo "       dbus-run-session startplasma-wayland"; fi
    fi

    echo ""
    echo -e "${BLUE}Repository / Repositorio: https://github.com/SirOtter0/void-desktop-setup${NC}"
    echo -e "${BLUE}Documentation / Documentación: https://docs.noctalia.dev/ & https://docs.voidlinux.org/${NC}"
    echo ""
}

main() {
    print_header
    setup_preflight

    # Every question comes first; nothing is installed until the summary is confirmed.
    log_info "Nothing is installed until you confirm / Nada se instala hasta que confirmes"
    detect_gpu
    ask_desktops
    ask_network
    confirm_installation

    prepare_repository
    install_gpu_drivers
    install_desktops
    install_essentials
    configure_network
    configure_login
    enable_core_services
    configure_shell_files
    print_summary
}

if [[ "${BASH_SOURCE[0]:-$0}" == "$0" ]]; then
    main
fi
