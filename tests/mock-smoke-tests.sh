#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET_SCRIPT="$REPO_DIR/void-desktop-setup.sh"
[[ -x "$TARGET_SCRIPT" ]] || { echo 'Setup script must be executable' >&2; exit 1; }
TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT
SCENARIOS=0

fail() { echo "Assertion failed: $*" >&2; exit 1; }
assert_contains() { grep -Eq -- "$2" "$1" || fail "expected '$2' in $1"; }
assert_not_contains() { if grep -Eq -- "$2" "$1"; then fail "unexpected '$2' in $1"; fi; }
assert_absent() { [[ ! -e "$1" && ! -L "$1" ]] || fail "unexpected path $1"; }
assert_link() { [[ -L "$1" && "$(readlink "$1")" == "$2" ]] || fail "incorrect link $1 -> $2"; }
assert_package() { assert_contains "$CASE_DIR/packages" "^$1$"; }
# What is still on the console when the installation ends.
save_summary() { sed 's/\x1b\[[0-9;]*m//g' "$CASE_DIR/run.log" | sed -n '/Setup completed successfully\|Instalación completada/,$p' > "$CASE_DIR/summary"; }
assert_no_package() { assert_not_contains "$CASE_DIR/packages" "^$1$"; }
# Niri's shortcuts, one per line: the keys and what they do. It rejects the whole file if one is
# repeated, whatever the order of its modifiers.
save_shortcuts() {
    sed -n '/^binds {$/,/^}$/s|^ *\([^ /][^ ]*\) .*{ \(.*\); }.*$|\1 \2|p' "$CASE_DIR/home/.config/niri/config.kdl" > "$CASE_DIR/shortcuts"
    local repeated
    repeated="$(awk '{
        keys = tolower($1); key = keys; sub(/.*\+/, "", key)
        print (keys ~ /mod\+/) (keys ~ /ctrl\+/) (keys ~ /shift\+/) (keys ~ /alt\+/) (keys ~ /mod5\+/), key
    }' "$CASE_DIR/shortcuts" | sort | uniq -d)"
    [[ -z "$repeated" ]] || fail "repeated shortcuts in $CASE_DIR: $repeated"
}
assert_shortcut() { grep -Fxq -- "$1 $2" "$CASE_DIR/shortcuts" || fail "'$1' does not do '$2' in $CASE_DIR"; }

new_case() {
    CASE_DIR="$TMP_ROOT/$1"
    # Its path is written in the desktops' files, so it must not contain the name of the case.
    LAUNCHER="$TMP_ROOT/local-bin/void-desktop-pipewire"
    rm -rf "${LAUNCHER%/*}"
    mkdir -p "${LAUNCHER%/*}"
    mkdir -p "$CASE_DIR"/{bin,sv,services,home,etc,backgrounds,noctalia-greeter,applications,system-repos,sessions,system-sessions}
    printf '[Desktop Entry]\nName=Niri\nExec=/usr/bin/niri --session\nType=Application\nDesktopNames=niri\n' > "$CASE_DIR/system-sessions/niri.desktop"
    printf '[Desktop Entry]\nName=Sway\nExec=sway\nType=Application\nDesktopNames=sway;wlroots\n' > "$CASE_DIR/system-sessions/sway.desktop"
    mkdir -p "$CASE_DIR/examples"/{pipewire,wireplumber} "$CASE_DIR/alsa-share" "$CASE_DIR/etc/alsa" "$CASE_DIR/etc/pipewire" "$CASE_DIR/etc/turnstile"
    local svc
    # Audio service dirs deliberately exist: the script must never enable them.
    for svc in dbus bluetoothd greetd sddm NetworkManager elogind seatd turnstiled pipewire wireplumber pipewire-pulse pulseaudio dhcpcd wpa_supplicant iwd connmand wicd; do
        mkdir -p "$CASE_DIR/sv/$svc"
    done
    touch "$CASE_DIR/examples/pipewire/20-pipewire-pulse.conf" "$CASE_DIR/examples/wireplumber/10-wireplumber.conf"
    touch "$CASE_DIR/alsa-share/50-pipewire.conf" "$CASE_DIR/alsa-share/99-pipewire-default.conf"
    printf '[Desktop Entry]\nExec=pipewire\n' > "$CASE_DIR/applications/pipewire.desktop"
    : > "$CASE_DIR/packages"
    : > "$CASE_DIR/actions"
    echo tester > "$CASE_DIR/groups"
    GPU_OUTPUT='00:02.0 VGA compatible controller: Intel Corporation UHD Graphics 620 [8086:5917]'
    MISSING_CMDS=""
    UNAVAILABLE_PACKAGE=""
    FAIL_SV=0
    FAIL_SV_SVC=""
    FAIL_NM_LINK=0
    INTERRUPT=0
    # ok, unreachable or unapproved. XBPS treats the last two very differently:
    # `-S` succeeds without a reachable repository, but its packages do not exist;
    # an unapproved key is asked for on stdin, even with -y, and every sync fails
    # until it is accepted.
    UNIVERSAL_REPO=ok
    LANGUAGE=1 # 1 = English, 2 = Spanish, '' = Enter
    KEYBOARD=1 # 1 = Spanish (Spain); '' = Enter
    LOCALE=()  # The system's language, as arguments for env.
    cat > "$CASE_DIR/bin/xbps-install" <<'EOS'
#!/usr/bin/env bash
printf 'xbps-install %s\n' "$*" >> "$MOCK_ROOT/actions"
if [[ "$MOCK_UNIVERSAL_REPO" == unapproved && ! -e "$MOCK_ROOT/key-approved" ]] && grep -qs '^repository=.*universalrepo' "$MOCK_ROOT"/{etc,system-repos}/*.conf; then
    read -r answer && [[ -z "$answer" || "$answer" == [yY]* ]] || exit 1
    touch "$MOCK_ROOT/key-approved"
fi
for pkg in "$@"; do
    [[ "$pkg" == -* ]] && continue
    xbps-query -R -p pkgver "$pkg" || exit 2
done
for pkg in "$@"; do
    [[ "$pkg" == -* ]] && continue
    grep -qxF "$pkg" "$MOCK_ROOT/packages" || echo "$pkg" >> "$MOCK_ROOT/packages"
done
EOS
    cat > "$CASE_DIR/bin/xbps-query" <<'EOS'
#!/usr/bin/env bash
pkg="${!#}"
if [[ "$1" == -R ]]; then
    [[ "$pkg" != "${MOCK_UNAVAILABLE_PACKAGE:-}" ]] || exit 2
    case "$pkg" in
        noctalia|noctalia-greeter|umbriel|xdg-desktop-portal-umbriel)
            [[ "$MOCK_UNIVERSAL_REPO" != unreachable ]] && grep -qs '^repository=.*universalrepo' "$MOCK_ROOT"/{etc,system-repos}/*.conf || exit 2
            ;;
    esac
else
    grep -qxF "$pkg" "$MOCK_ROOT/packages" || exit 2
fi
EOS
    cat > "$CASE_DIR/bin/lspci" <<'EOS'
#!/usr/bin/env bash
printf '%s\n' "$MOCK_LSPCI_OUTPUT"
EOS
    cat > "$CASE_DIR/bin/getent" <<'EOS'
#!/usr/bin/env bash
case "$1" in
    passwd) echo "tester:x:1000:1000::$VDS_CURRENT_HOME:/bin/bash" ;;
    group) echo "$2:x:1000:" ;;
    *) exit 1 ;;
esac
EOS
    cat > "$CASE_DIR/bin/id" <<'EOS'
#!/usr/bin/env bash
paste -sd ' ' "$MOCK_ROOT/groups"
EOS
    cat > "$CASE_DIR/bin/usermod" <<'EOS'
#!/usr/bin/env bash
printf 'usermod %s\n' "$*" >> "$MOCK_ROOT/actions"
echo "$2" >> "$MOCK_ROOT/groups"
EOS
    cat > "$CASE_DIR/bin/sv" <<'EOS'
#!/usr/bin/env bash
printf 'sv %s\n' "$*" >> "$MOCK_ROOT/actions"
# It answers once runsv has started, which is when runsv looks for a "down" file.
if [[ "$1" == status ]]; then
    if [[ -e "$2/down" ]]; then echo "${2##*/} waits"; else echo "${2##*/} starts"; fi >> "$MOCK_ROOT/runsv"
    if [[ "${MOCK_INTERRUPT:-0}" == 1 ]]; then kill -TERM 0; fi # Like closing the terminal.
fi
if [[ "$1" == down && -n "${MOCK_FAIL_SV_SVC:-}" && "${2##*/}" == "$MOCK_FAIL_SV_SVC" ]]; then
    exit 1
fi
exit "${MOCK_FAIL_SV:-0}"
EOS
    cat > "$CASE_DIR/bin/ln" <<'EOS'
#!/usr/bin/env bash
if [[ "${MOCK_FAIL_NM_LINK:-0}" == 1 && "${!#}" == "$MOCK_ROOT/services/NetworkManager" ]]; then
    printf 'ln failed NetworkManager\n' >> "$MOCK_ROOT/actions"
    exit 1
fi
exec /usr/bin/ln "$@"
EOS
    cat > "$CASE_DIR/bin/sleep" <<'EOS'
#!/usr/bin/env bash
printf 'sleep %s\n' "$*" >> "$MOCK_ROOT/actions"
EOS
    cat > "$CASE_DIR/bin/chown" <<'EOS'
#!/usr/bin/env bash
printf 'chown %s\n' "$*" >> "$MOCK_ROOT/actions"
EOS
    for svc in niri noctalia noctalia-greeter-session; do
        printf '#!/usr/bin/env bash\nexit 0\n' > "$CASE_DIR/bin/$svc"
    done
    chmod +x "$CASE_DIR/bin"/*
    cat > "$CASE_DIR/runner.sh" <<'EOS'
#!/usr/bin/env bash
set -euo pipefail
# Source the actual script; mock only platform validation, not file/service logic.
# shellcheck source=../void-desktop-setup.sh
source "$TARGET_SCRIPT"
command() {
    if [[ "${1:-}" == -v && " ${MOCK_MISSING_CMDS:-} " == *" ${2:-} "* ]]; then
        return 1
    fi
    builtin command "$@"
}
setup_preflight() {
    exec {TTY_FD}<"$TTY_INPUT"
}
main
EOS
}

# Text that only appears in one language. Paths and package names must not match it.
SPANISH='[áéíóúñ¿¡]|\b(los|las|para|con|sin|una|del|que|ya|elige|pulsa|ninguno|instalando|servicios|gestor)\b'
ENGLISH='\b(the|and|with|for|not|from|this|your|choose|press|only|none|already|existing|missing|manually|preserv(ed|ing)|install(ed|ing)|enabl(ed|ing)|configured|selected|skipped|unavailable|detected|review|window)\b'

# Language and keyboard come first. Then, in order: [GPU], window managers, environment, greeter,
# [repository], NetworkManager, [network migration], start and, once installing, [repository key].
run_case() {
    local input="$1" mode="${2:-apply}" expected="${3:-0}"
    printf '%s\n' "$LANGUAGE" "$KEYBOARD" "$input" > "$CASE_DIR/input"
    local args=()
    local entrypoint="$CASE_DIR/runner.sh"
    if [[ "$mode" == dry || "$mode" == direct-dry || "$mode" == pipe-dry ]]; then
        args=(--dry-run)
    fi
    local launch=(bash "$entrypoint" "${args[@]}")
    if [[ "$mode" == direct-dry ]]; then
        launch=("$TARGET_SCRIPT" "${args[@]}")
    elif [[ "$mode" == pipe-dry ]]; then
        launch=(bash -s -- "${args[@]}")
    fi
    local status=0
    # The legacy dry-run hook is intentionally set: it must not execute mutations.
    env "${LOCALE[@]}" PATH="$CASE_DIR/bin:$PATH" TARGET_SCRIPT="$TARGET_SCRIPT" \
        MOCK_ROOT="$CASE_DIR" MOCK_LSPCI_OUTPUT="$GPU_OUTPUT" MOCK_MISSING_CMDS="$MISSING_CMDS" \
        MOCK_UNAVAILABLE_PACKAGE="$UNAVAILABLE_PACKAGE" MOCK_FAIL_SV="$FAIL_SV" MOCK_FAIL_SV_SVC="$FAIL_SV_SVC" MOCK_FAIL_NM_LINK="$FAIL_NM_LINK" \
        MOCK_UNIVERSAL_REPO="$UNIVERSAL_REPO" MOCK_INTERRUPT="$INTERRUPT" \
        VDS_CURRENT_USER=tester VDS_CURRENT_HOME="$CASE_DIR/home" VDS_INPUT_FILE="$CASE_DIR/input" \
        VDS_ALLOW_NON_ROOT=1 VDS_DRY_RUN_EXEC=1 \
        VDS_SV_DIR="$CASE_DIR/sv" VDS_SERVICE_DIR="$CASE_DIR/services" \
        VDS_XBPS_REPO_CONF="$CASE_DIR/etc/universalrepository.conf" VDS_XBPS_SYSTEM_REPO_DIR="$CASE_DIR/system-repos" \
        VDS_NVIDIA_MODPROBE_CONF="$CASE_DIR/etc/nvidia.conf" VDS_INTEL_PROFILE_CONF="$CASE_DIR/etc/intel.sh" \
        VDS_GREETD_CONF="$CASE_DIR/etc/greetd.toml" VDS_BACKGROUND_DIR="$CASE_DIR/backgrounds" \
        VDS_WAYLAND_SESSIONS_DIR="$CASE_DIR/sessions" VDS_SYSTEM_WAYLAND_SESSIONS_DIR="$CASE_DIR/system-sessions" \
        VDS_NOCTALIA_GREETER_DIR="$CASE_DIR/noctalia-greeter" VDS_EXAMPLES_DIR="$CASE_DIR/examples" \
        VDS_APPLICATIONS_DIR="$CASE_DIR/applications" VDS_ALSA_SHARE_DIR="$CASE_DIR/alsa-share" \
        VDS_ALSA_CONF_DIR="$CASE_DIR/etc/alsa" VDS_PIPEWIRE_SYSTEM_DIR="$CASE_DIR/etc/pipewire" \
        VDS_TURNSTILE_CONF="$CASE_DIR/etc/turnstile/turnstiled.conf" VDS_PIPEWIRE_LAUNCHER="$LAUNCHER" \
        VDS_XORG_CONF_DIR="$CASE_DIR/etc/X11/xorg.conf.d" VDS_RC_CONF="$CASE_DIR/etc/rc.conf" \
        timeout 15 "${launch[@]}" < "$TARGET_SCRIPT" > "$CASE_DIR/run.log" 2>&1 || status=$?
    if [[ "$status" != "$expected" ]]; then
        cat "$CASE_DIR/run.log" >&2
        fail "$CASE_DIR: exit $status, expected $expected"
    fi
    # Only the header and the language question itself may show both languages.
    sed 's/\x1b\[[0-9;]*m//g' "$CASE_DIR/run.log" | sed '1,/^  > /d' > "$CASE_DIR/after-language"
    case "$LANGUAGE" in
        1) assert_not_contains "$CASE_DIR/after-language" "$SPANISH" ;;
        2) assert_not_contains "$CASE_DIR/after-language" "$ENGLISH" ;;
    esac
    SCENARIOS=$((SCENARIOS + 1))
}

# The runner mocks the preflight, so exercise its distribution check directly.
check_os() {
    VDS_OS_RELEASE="$CASE_DIR/os-release" TARGET_SCRIPT="$TARGET_SCRIPT" \
        bash -c 'source "$TARGET_SCRIPT"; require_void_linux' _ "$@" > "$CASE_DIR/run.log" 2>&1
}

snapshot() {
    # Include contents, link targets, modes, inode/mtime and state from mocked commands.
    local path
    for path in "$CASE_DIR/home" "$CASE_DIR/etc" "$CASE_DIR/services" "$CASE_DIR/backgrounds" "$CASE_DIR/noctalia-greeter" "${LAUNCHER%/*}"; do
        find "$path" -printf '%p %y %m %i %T@ %l\n' | sort
        find "$path" -type f -exec sha256sum {} + | sort
    done
    sha256sum "$CASE_DIR/packages" "$CASE_DIR/groups"
}
snapshot_session_stack() {
    local path
    for path in "$CASE_DIR/services/elogind" "$CASE_DIR/services/seatd" "$CASE_DIR/services/turnstiled" "$CASE_DIR/etc/turnstile/turnstiled.conf"; do
        if [[ -e "$path" || -L "$path" ]]; then
            stat --printf='%n %F %a %i %y %N\n' "$path"
            if [[ -f "$path" ]]; then sha256sum "$path"; fi
        else
            printf '%s absent\n' "$path"
        fi
    done
}
assert_audio() {
    assert_package dbus
    assert_package pipewire
    assert_package wireplumber
    assert_package alsa-pipewire
    assert_package libspa-bluetooth
    assert_link "$CASE_DIR/home/.config/pipewire/pipewire.conf.d/10-wireplumber.conf" "$CASE_DIR/examples/wireplumber/10-wireplumber.conf"
    assert_link "$CASE_DIR/home/.config/pipewire/pipewire.conf.d/20-pipewire-pulse.conf" "$CASE_DIR/examples/pipewire/20-pipewire-pulse.conf"
    assert_link "$CASE_DIR/etc/alsa/50-pipewire.conf" "$CASE_DIR/alsa-share/50-pipewire.conf"
    assert_link "$CASE_DIR/etc/alsa/99-pipewire-default.conf" "$CASE_DIR/alsa-share/99-pipewire-default.conf"
    assert_link "$CASE_DIR/services/bluetoothd" "$CASE_DIR/sv/bluetoothd"
    assert_contains "$CASE_DIR/groups" '^bluetooth$'
    assert_absent "$CASE_DIR/services/pipewire"
    assert_absent "$CASE_DIR/services/wireplumber"
    assert_absent "$CASE_DIR/services/pipewire-pulse"
}

new_case intel_sway_clean_nm
run_case $'2\n\n\ny\ny'
assert_package mesa-dri
assert_package vulkan-loader
assert_package mesa-vulkan-intel
assert_package intel-media-driver
assert_package elogind
assert_package wireplumber-elogind
assert_no_package seatd
# PAM starts elogind through D-Bus. Its service would restart forever once that happens.
assert_absent "$CASE_DIR/services/elogind"
assert_link "$CASE_DIR/services/dbus" "$CASE_DIR/sv/dbus"
assert_not_contains "$CASE_DIR/run.log" 'services skipped|acpid'
assert_link "$CASE_DIR/services/NetworkManager" "$CASE_DIR/sv/NetworkManager"
assert_contains "$CASE_DIR/groups" '^network$'
assert_contains "$CASE_DIR/home/.config/sway/config" '^include /etc/sway/config$'
# Void's default config launches foot and wmenu, which are not installed here.
assert_contains "$CASE_DIR/home/.config/sway/config" '^bindsym --no-warn .mod\+Return exec kitty$'
assert_contains "$CASE_DIR/home/.config/sway/config" '^bindsym --no-warn .mod\+d exec fuzzel$'
assert_not_contains "$CASE_DIR/home/.config/sway/config" 'noctalia|bar-0'
assert_contains "$CASE_DIR/sessions/sway.desktop" '^Exec=dbus-run-session /usr/bin/sway$' # For a greeter added later.
assert_contains "$CASE_DIR/home/.config/sway/config" "^exec $LAUNCHER\$"
assert_contains "$CASE_DIR/home/.config/sway/config" '^exec dbus-update-activation-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=sway$'
assert_package xdg-desktop-portal-wlr
assert_package xdg-desktop-portal-gtk
assert_no_package xdg-desktop-portal-kde
assert_no_package xdg-desktop-portal-gnome
assert_contains "$CASE_DIR/home/.config/xdg-desktop-portal/sway-portals.conf" 'ScreenCast=wlr;'
assert_audio
assert_contains "$CASE_DIR/actions" 'chown tester: .*/home/\.config$'
assert_contains "$CASE_DIR/actions" 'chown -h tester: .*/10-wireplumber\.conf$'
snapshot > "$CASE_DIR/before"
cp "$CASE_DIR/actions" "$CASE_DIR/actions-before"
run_case $'2\n\n\ny\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || { diff -u "$CASE_DIR/before" "$CASE_DIR/after"; fail 'second run changed filesystem/state'; }
cmp "$CASE_DIR/actions-before" "$CASE_DIR/actions" || fail 'second run repeated mutations'

new_case old_intel
GPU_OUTPUT='00:02.0 VGA compatible controller: Intel Corporation HD Graphics 3000'
run_case $'\n2\n\nn\ny'
assert_package libva-intel-driver
assert_contains "$CASE_DIR/etc/intel.sh" 'LIBVA_DRIVER_NAME=i965'
assert_contains "$CASE_DIR/etc/intel.sh" 'VDPAU_DRIVER=va_gl'
assert_package libvdpau-va-gl

# `lspci -nn` names often omit the model or generation; iHD starts at Broadwell and skips Cherry Trail.
for description in '2nd Generation Core Processor Family Integrated Graphics Controller [8086:0126]' 'Xeon E3-1200 v3/4th Gen Core Processor Integrated Graphics Controller [8086:0412]' 'Atom Processor Z36xxx/Z37xxx Series Graphics & Display [8086:0f31]' 'Atom/Celeron/Pentium Processor x5-E8000/J3xxx/N3xxx Integrated Graphics Controller [8086:22b1]' 'Mobile 4 Series Chipset Integrated Graphics Controller [8086:2a42]'; do
    new_case "old_intel_unnamed_$SCENARIOS"
    GPU_OUTPUT="00:02.0 VGA compatible controller [0300]: Intel Corporation $description (rev 09)"
    run_case $'2\n\n\nn\ny'
    assert_package libva-intel-driver
    assert_no_package intel-media-driver
    assert_contains "$CASE_DIR/etc/intel.sh" 'LIBVA_DRIVER_NAME=i965'
done

new_case modern_intel
GPU_OUTPUT='00:02.0 VGA compatible controller [0300]: Intel Corporation 11th Gen Core Processor GT2 [Iris Xe Graphics] [8086:9a49] (rev 01)'
run_case $'2\n\n\nn\ny'
assert_package intel-media-driver
assert_contains "$CASE_DIR/etc/intel.sh" 'LIBVA_DRIVER_NAME=iHD'

# Sound cards and SSDs with "3D" in their name are not GPUs.
new_case gpu_lookalikes
GPU_OUTPUT=$'01:00.0 Non-Volatile memory controller [0108]: Intel Corporation NVMe Datacenter SSD [3DNAND, Beta Rock Controller] [8086:0a54]\n03:00.0 VGA compatible controller [0300]: Advanced Micro Devices, Inc. [AMD/ATI] Navi 24 [Radeon RX 6400/6500 XT/6500M] [1002:743f]\n05:00.0 Audio device [0403]: Creative Labs CA0132 Sound Core3D [Sound Blaster Recon3D / Z-Series / Sound BlasterX AE-5 Plus] [1102:0012]'
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'GPUs detected: 1$'
assert_package mesa-vulkan-radeon
assert_no_package mesa-vulkan-intel
assert_absent "$CASE_DIR/etc/intel.sh"

new_case amd_all
GPU_OUTPUT='01:00.0 VGA compatible controller: Advanced Micro Devices, Inc. [AMD/ATI] Navi 24 [Radeon RX 6400]'
run_case $'1 2 3 1\n1 2 2\n1\ny\nn\ny'
for pkg in mesa-dri vulkan-loader mesa-vulkan-radeon mesa-vaapi linux-firmware-amd kde-plasma niri sway umbriel noctalia xdg-desktop-portal-umbriel xdg-desktop-portal-gnome xdg-desktop-portal-wlr xdg-desktop-portal-kde xdg-desktop-portal-gtk; do assert_package "$pkg"; done
[[ "$(grep -cx niri "$CASE_DIR/packages")" == 1 ]] || fail 'duplicate niri'
assert_contains "$CASE_DIR/home/.config/niri/config.kdl" "^spawn-at-startup \"$LAUNCHER\"\$"
assert_contains "$CASE_DIR/home/.config/niri/config.kdl" '^spawn-at-startup "noctalia" "--daemon"$'
assert_contains "$CASE_DIR/home/.config/niri/config.kdl" 'XCURSOR_SIZE "24"'
assert_contains "$CASE_DIR/home/.config/xdg-desktop-portal/niri-portals.conf" 'FileChooser=gtk;'
assert_contains "$CASE_DIR/home/.config/xdg-desktop-portal/niri-portals.conf" 'Secret=gnome-keyring;'
assert_package gnome-keyring
assert_contains "$CASE_DIR/home/.config/autostart/pipewire.desktop" "^Exec=$LAUNCHER\$"
assert_contains "$CASE_DIR/etc/universalrepository.conf" '^repository=https://universalrepo.pages.dev/void$'
assert_audio
snapshot > "$CASE_DIR/before"
run_case $'1 2 3\n1 2\n1\nn\ny' # Existing repo must not prompt for approval again.
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'all-desktop repeat changed files'

# All requested NVIDIA generations; Pascal fixture no longer expects modern nvidia.
for spec in 'turing:TU106 [GeForce RTX 2060]:nvidia' 'ampere:GA104 [GeForce RTX 3070]:nvidia' 'ada:AD106 [GeForce RTX 4060 Ti]:nvidia' 'blackwell:GB203 [GeForce RTX 5080]:nvidia' 'maxwell:GM107 [GeForce GTX 750 Ti]:nvidia580' 'pascal:GP107M [GeForce GTX 1050 Mobile]:nvidia580' 'volta:GV100 [TITAN V]:nvidia580' 'kepler:GK104 [GeForce GTX 680]:nvidia470' 'fermi:GF108 [GeForce GT 430]:nvidia390'; do
    IFS=: read -r name description driver <<< "$spec"
    new_case "nvidia_$name"
    GPU_OUTPUT="01:00.0 VGA compatible controller: NVIDIA Corporation $description [10de:0001]"
    run_case $'\n2\n\nn\ny'
    assert_package "$driver"
    assert_package "${driver}-opencl"
    assert_no_package nvidia-settings
    for other in nvidia nvidia580 nvidia470 nvidia390; do
        [[ "$other" == "$driver" ]] || assert_no_package "$other"
    done
    if [[ "$driver" == nvidia390 ]]; then
        assert_absent "$CASE_DIR/etc/nvidia.conf"
    else
        assert_contains "$CASE_DIR/etc/nvidia.conf" '^options nvidia-drm modeset=1$'
    fi
    assert_package kde-plasma
    assert_package xdg-desktop-portal-kde
    assert_no_package xdg-desktop-portal-wlr
    assert_no_package xdg-desktop-portal-gnome
    assert_audio
    if [[ "$name" == ada ]]; then
        snapshot > "$CASE_DIR/before"
        run_case $'\n2\n\nn\ny'
        snapshot > "$CASE_DIR/after"
        cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'NVIDIA repeat changed files'
        printf 'options nvidia-drm modeset=0\n' > "$CASE_DIR/etc/nvidia.conf"
        run_case $'\n2\n\nn\ny'
        assert_contains "$CASE_DIR/etc/nvidia.conf" 'modeset=0'
        assert_contains "$CASE_DIR/run.log" 'Preserving existing configuration'
    fi
done

for description in 'G92 [GeForce 8800 GT]' 'Unknown GPU [10de:ffff]' 'GeForce GT 730'; do
    new_case "nvidia_fallback_$SCENARIOS"
    GPU_OUTPUT="01:00.0 VGA compatible controller: NVIDIA Corporation $description"
    run_case $'2\n\n\nn\ny'
    assert_package mesa-dri
    assert_package vulkan-loader
    for driver in nvidia nvidia580 nvidia470 nvidia390; do assert_no_package "$driver"; done
    assert_no_package void-repo-nonfree
    assert_absent "$CASE_DIR/etc/nvidia.conf"
done

new_case nvidia_unavailable
GPU_OUTPUT='01:00.0 VGA compatible controller: NVIDIA Corporation AD106 [GeForce RTX 4060 Ti]'
UNAVAILABLE_PACKAGE=nvidia
run_case $'2\n\n\nn\ny'
assert_no_package nvidia
assert_package mesa-dri
assert_contains "$CASE_DIR/run.log" 'unavailable for this architecture'

new_case nvidia_existing_other_branch
GPU_OUTPUT='01:00.0 VGA compatible controller: NVIDIA Corporation AD106 [GeForce RTX 4060 Ti]'
echo nvidia470 > "$CASE_DIR/packages"
run_case $'\n2\n\nn\ny'
assert_no_package nvidia
assert_contains "$CASE_DIR/run.log" 'Existing nvidia470 conflicts'

new_case hybrid_pascal
GPU_OUTPUT=$'0000:00:02.0 VGA compatible controller [0300]: Intel Corporation UHD Graphics 620 [8086:5917]\n0000:01:00.0 3D controller [0302]: NVIDIA Corporation GP107M [GeForce GTX 1050 Mobile] [10de:1c8d]'
run_case $'3\n\n2\n\nn\ny'
assert_package mesa-vulkan-intel
assert_package nvidia580
assert_no_package nvidia

new_case dedicated_pascal
GPU_OUTPUT=$'00:02.0 VGA compatible controller: Intel Corporation UHD Graphics 620\n01:00.0 3D controller: NVIDIA Corporation GP107M [GeForce GTX 1050 Mobile]'
run_case $'1\n\n2\n\nn\ny'
assert_package nvidia580
assert_no_package mesa-vulkan-intel

# Ryzen processors pair their own GPU with a dedicated card.
new_case integrated_amd
GPU_OUTPUT=$'01:00.0 VGA compatible controller [0300]: NVIDIA Corporation AD106 [GeForce RTX 4060 Ti] [10de:2803]\n0e:00.0 VGA compatible controller [0300]: Advanced Micro Devices, Inc. [AMD/ATI] Raphael [1002:164e]'
run_case $'2\n2\n\n\nn\ny'
assert_package mesa-vulkan-radeon
assert_no_package nvidia

new_case mixed_nvidia
GPU_OUTPUT=$'00:02.0 VGA compatible controller: NVIDIA Corporation AD106\n01:00.0 VGA compatible controller: NVIDIA Corporation GP107M'
run_case $'3\n2\n\n\nn\ny'
assert_package mesa-dri
assert_no_package nvidia
assert_no_package nvidia580

new_case no_gpu
GPU_OUTPUT=''
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'GPU: +not detected'
assert_package mesa-dri
assert_package vulkan-loader

new_case unknown_gpu
GPU_OUTPUT='00:00.0 Display controller: Unknown Vendor [1234:ffff]'
run_case $'2\n\n\nn\ny'
assert_package mesa-dri
assert_package vulkan-loader

for compositor in 1 2; do
    new_case "seatd_$compositor"
    ln -s "$CASE_DIR/sv/seatd" "$CASE_DIR/services/seatd"
    run_case "$(printf '%s\n\n\nn\ny\n' "$compositor")"
    assert_package seatd
    assert_package turnstile
    assert_no_package elogind
    assert_link "$CASE_DIR/services/turnstiled" "$CASE_DIR/sv/turnstiled"
    for group in _seatd audio video; do assert_contains "$CASE_DIR/groups" "^$group$"; done
done
new_case turnstile_existing
ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
run_case $'2\n\n\nn\ny'
assert_package seatd
assert_no_package elogind

new_case kde_alternative_seat
ln -s "$CASE_DIR/sv/seatd" "$CASE_DIR/services/seatd"
run_case $'\n2\n\nn\ny'
assert_package kde-plasma
assert_package elogind
assert_absent "$CASE_DIR/services/elogind"
assert_link "$CASE_DIR/services/seatd" "$CASE_DIR/sv/seatd"
assert_no_package turnstile

# Migration takes place only with explicit consent, never with custom service dirs.
for svc in dhcpcd wpa_supplicant dhcpcd-eth0 wpa_supplicant-wlan0 dhclient udhcpc iwd connmand wicd; do
    new_case "network_$svc"
    mkdir -p "$CASE_DIR/sv/$svc"
    ln -s "$CASE_DIR/sv/$svc" "$CASE_DIR/services/$svc"
    run_case $'2\n\n\ny\ny\ny'
    assert_absent "$CASE_DIR/services/$svc"
    assert_link "$CASE_DIR/services/NetworkManager" "$CASE_DIR/sv/NetworkManager"
    assert_contains "$CASE_DIR/actions" "sv down .*/$svc$"
    # Installing NM must precede stopping the old service.
    nm_line="$(grep -n 'xbps-install .*NetworkManager' "$CASE_DIR/actions" | cut -d: -f1)"
    stop_line="$(grep -n 'sv down' "$CASE_DIR/actions" | cut -d: -f1)"
    [[ "$nm_line" -lt "$stop_line" ]] || fail 'connection stopped before downloads'
    cp "$CASE_DIR/actions" "$CASE_DIR/actions-before"
    run_case $'2\n\n\ny\ny'
    cmp "$CASE_DIR/actions-before" "$CASE_DIR/actions" || fail 'repeated network migration'
done
new_case network_declined
ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
ln -s "$CASE_DIR/sv/wpa_supplicant" "$CASE_DIR/services/wpa_supplicant"
run_case $'2\n\n\ny\nn\ny'
assert_link "$CASE_DIR/services/dhcpcd" "$CASE_DIR/sv/dhcpcd"
assert_link "$CASE_DIR/services/wpa_supplicant" "$CASE_DIR/sv/wpa_supplicant"
assert_absent "$CASE_DIR/services/NetworkManager"
assert_no_package NetworkManager

new_case network_custom
mkdir "$CASE_DIR/services/dhcpcd"
run_case $'2\n\n\ny\ny'
assert_absent "$CASE_DIR/services/NetworkManager"
assert_contains "$CASE_DIR/run.log" 'Custom network service'
new_case network_missing_nm
rm -r "$CASE_DIR/sv/NetworkManager"
ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
run_case $'2\n\n\ny\ny\ny'
assert_link "$CASE_DIR/services/dhcpcd" "$CASE_DIR/sv/dhcpcd"
assert_not_contains "$CASE_DIR/actions" 'sv down'
new_case network_stop_failure
ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
FAIL_SV=1
run_case $'2\n\n\ny\ny\ny' apply 1
assert_absent "$CASE_DIR/services/NetworkManager"
assert_link "$CASE_DIR/services/dhcpcd" "$CASE_DIR/sv/dhcpcd"

new_case network_partial_stop_failure
ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
ln -s "$CASE_DIR/sv/wpa_supplicant" "$CASE_DIR/services/wpa_supplicant"
FAIL_SV_SVC=wpa_supplicant
run_case $'2\n\n\ny\ny\ny' apply 1
assert_absent "$CASE_DIR/services/NetworkManager"
assert_link "$CASE_DIR/services/dhcpcd" "$CASE_DIR/sv/dhcpcd"
assert_link "$CASE_DIR/services/wpa_supplicant" "$CASE_DIR/sv/wpa_supplicant"
assert_contains "$CASE_DIR/actions" 'sv up .*/dhcpcd$'
for svc in NetworkManager dbus; do
    new_case "network_down_$svc"
    : > "$CASE_DIR/sv/$svc/down"
    ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
    run_case $'2\n\n\ny\ny\ny'
    assert_link "$CASE_DIR/services/dhcpcd" "$CASE_DIR/sv/dhcpcd"
    assert_absent "$CASE_DIR/services/NetworkManager"
    assert_not_contains "$CASE_DIR/actions" 'sv down'
done

new_case network_enable_failure
ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
FAIL_NM_LINK=1
run_case $'2\n\n\ny\ny\ny' apply 1
assert_absent "$CASE_DIR/services/NetworkManager"
assert_link "$CASE_DIR/services/dhcpcd" "$CASE_DIR/sv/dhcpcd"
assert_contains "$CASE_DIR/actions" 'sv up .*/dhcpcd$'
assert_contains "$CASE_DIR/run.log" 'restoring previous network service links'

new_case noctalia_reject
run_case $'1\n1\n1\nn\n\nn\ny'
assert_package niri
assert_no_package noctalia
assert_no_package greetd
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_contains "$CASE_DIR/run.log" 'NOT maintained by Void Linux'
assert_contains "$CASE_DIR/home/.config/niri/config.kdl" "^spawn-at-startup \"$LAUNCHER\"\$"
assert_not_contains "$CASE_DIR/home/.config/niri/config.kdl" 'spawn-at-startup "noctalia"'
new_case noctalia_accept
run_case $'1\n1\n1\ny\nn\ny'
assert_package noctalia
assert_package dejavu-fonts-ttf
assert_contains "$CASE_DIR/sessions/niri.desktop" '^Exec=dbus-run-session /usr/bin/niri --session$'
assert_contains "$CASE_DIR/home/.config/niri/config.kdl" '^spawn-at-startup "noctalia" "--daemon"$'
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = ".*/noctalia-greeter-session"$'
assert_contains "$CASE_DIR/etc/greetd.toml" '^user = "_greeter"$'
assert_contains "$CASE_DIR/etc/greetd.toml" '^vt = 7$'
assert_contains "$CASE_DIR/run.log" 'Log in at Noctalia Greeter'
assert_contains "$CASE_DIR/home/.config/noctalia/00-void-desktop-setup.toml" '^\[wallpaper.default\]$'
assert_contains "$CASE_DIR/home/.config/noctalia/00-void-desktop-setup.toml" "^path = \"$CASE_DIR/backgrounds/void-desktop-setup-default.jpg\"$"
assert_contains "$CASE_DIR/noctalia-greeter/greeter.toml" '^\[appearance.palette\]$'
assert_contains "$CASE_DIR/noctalia-greeter/greeter.toml" '^fill_mode = "crop"$'
assert_contains "$CASE_DIR/noctalia-greeter/greeter.toml" "^path = \"$CASE_DIR/backgrounds/void-desktop-setup-default.jpg\"$"
assert_contains "$CASE_DIR/run.log" 'Noctalia Greeter configured'
assert_link "$CASE_DIR/services/greetd" "$CASE_DIR/sv/greetd"
new_case old_setup_wallpaper
cat > "$CASE_DIR/noctalia-greeter/greeter.toml" <<'EOF_OLD_WALLPAPER'
[appearance]
scheme = "Synced"
theme_mode = "dark"
[appearance.wallpaper]
path = "/usr/share/backgrounds/void-desktop-setup-default.jpg"
fill_mode = "cover"
EOF_OLD_WALLPAPER
cp "$CASE_DIR/noctalia-greeter/greeter.toml" "$CASE_DIR/original-greeter"
run_case $'1\n1\n1\ny\nn\ny'
cmp "$CASE_DIR/original-greeter" "$CASE_DIR/noctalia-greeter/greeter.toml.void-desktop-setup.bak" || fail 'greeter wallpaper backup differs'
assert_contains "$CASE_DIR/noctalia-greeter/greeter.toml" '^\[appearance.palette\]$'
snapshot > "$CASE_DIR/before"
run_case $'1\n1\n1\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'wallpaper repeat changed files'
new_case packaged_greeter_comments
printf '# Packaged defaults: no active settings\n' > "$CASE_DIR/noctalia-greeter/greeter.toml"
run_case $'1\n1\n1\ny\nn\ny'
assert_contains "$CASE_DIR/noctalia-greeter/greeter.toml" '^\[appearance.palette\]$'
assert_contains "$CASE_DIR/noctalia-greeter/greeter.toml.void-desktop-setup.bak" '^# Packaged defaults'
new_case custom_noctalia_config
mkdir -p "$CASE_DIR/home/.config/noctalia"
printf '[wallpaper.default]\npath = "/custom/image.jpg"\n' > "$CASE_DIR/home/.config/noctalia/custom.toml"
run_case $'1\n1\n1\ny\nn\ny'
assert_absent "$CASE_DIR/home/.config/noctalia/00-void-desktop-setup.toml"
assert_contains "$CASE_DIR/home/.config/noctalia/custom.toml" '^path = "/custom/image.jpg"$'
new_case custom_noctalia_state
mkdir -p "$CASE_DIR/home/.local/state/noctalia"
printf '[wallpaper.default]\npath = "/custom/state.jpg"\n' > "$CASE_DIR/home/.local/state/noctalia/settings.toml"
run_case $'1\n1\n1\ny\nn\ny'
assert_absent "$CASE_DIR/home/.config/noctalia/00-void-desktop-setup.toml"
assert_contains "$CASE_DIR/home/.local/state/noctalia/settings.toml" '^path = "/custom/state.jpg"$'
new_case custom_greeter_wallpaper
printf '[appearance.wallpaper]\npath = "/custom/greeter.jpg"\n' > "$CASE_DIR/noctalia-greeter/greeter.toml"
run_case $'1\n1\n1\ny\nn\ny'
assert_contains "$CASE_DIR/noctalia-greeter/greeter.toml" '^path = "/custom/greeter.jpg"$'
assert_absent "$CASE_DIR/noctalia-greeter/greeter.toml.void-desktop-setup.bak"
new_case linked_greeter_config
ln -s /missing/custom-greeter.toml "$CASE_DIR/noctalia-greeter/greeter.toml"
run_case $'1\n1\n1\ny\nn\ny'
assert_link "$CASE_DIR/noctalia-greeter/greeter.toml" /missing/custom-greeter.toml
new_case custom_local_niri_session
printf '[Desktop Entry]\nName=Niri\nExec=my-niri-session\n' > "$CASE_DIR/sessions/niri.desktop"
run_case $'1\n1\n1\ny\nn\ny'
assert_contains "$CASE_DIR/sessions/niri.desktop" '^Exec=my-niri-session$'
new_case custom_packaged_niri_session
printf '[Desktop Entry]\nName=Niri\nExec=my-niri-session\n' > "$CASE_DIR/system-sessions/niri.desktop"
run_case $'1\n1\n1\ny\nn\ny'
assert_absent "$CASE_DIR/sessions/niri.desktop"
assert_contains "$CASE_DIR/run.log" 'Custom or missing Niri session preserved'
new_case sway_session_from_greeter
run_case $'1 2\n1\n1\ny\nn\ny'
assert_contains "$CASE_DIR/sessions/sway.desktop" '^Exec=dbus-run-session /usr/bin/sway$'
assert_contains "$CASE_DIR/sessions/sway.desktop" '^DesktopNames=sway;wlroots$'
new_case sway_added_after_greeter
run_case $'1\n1\n1\ny\nn\ny'
assert_absent "$CASE_DIR/sessions/sway.desktop"
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/sessions/sway.desktop" '^Exec=dbus-run-session /usr/bin/sway$'
new_case custom_packaged_sway_session
printf '[Desktop Entry]\nName=Sway\nExec=my-sway\n' > "$CASE_DIR/system-sessions/sway.desktop"
run_case $'1 2\n1\n1\ny\nn\ny'
assert_absent "$CASE_DIR/sessions/sway.desktop"
assert_contains "$CASE_DIR/run.log" 'Custom or missing Sway session preserved'
new_case stock_greetd
cat > "$CASE_DIR/etc/greetd.toml" <<'EOF_STOCK_GREETD'
[terminal]
# Packaged greetd default
vt = 7

[default_session]
command = "agreety --cmd /bin/sh"
user = "_greeter"
EOF_STOCK_GREETD
cp "$CASE_DIR/etc/greetd.toml" "$CASE_DIR/stock-original"
run_case $'1\n1\n1\ny\nn\ny'
cmp "$CASE_DIR/stock-original" "$CASE_DIR/etc/greetd.toml.void-desktop-setup.bak" || fail 'stock greetd backup differs'
# agetty owns tty1-6 on Void, so the packaged virtual terminal must survive.
assert_contains "$CASE_DIR/etc/greetd.toml" '^vt = 7$'
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = ".*/noctalia-greeter-session"$'
assert_link "$CASE_DIR/services/greetd" "$CASE_DIR/sv/greetd"
snapshot > "$CASE_DIR/before"
run_case $'1\n1\n1\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'stock greetd repeat changed files'
new_case custom_greetd
printf '[default_session]\ncommand = "custom-greeter"\nuser = "_greeter"\n' > "$CASE_DIR/etc/greetd.toml"
run_case $'1\n1\n1\ny\nn\ny'
assert_contains "$CASE_DIR/run.log" 'Existing greetd configuration preserved'
assert_contains "$CASE_DIR/run.log" 'Noctalia Greeter is installed but not active'
assert_absent "$CASE_DIR/services/greetd"
assert_absent "$CASE_DIR/etc/greetd.toml.void-desktop-setup.bak"
assert_not_contains "$CASE_DIR/run.log" 'Log in at Noctalia Greeter'
new_case stock_greetd_without_vt
printf '[default_session]\ncommand = "agreety --cmd /bin/sh"\nuser = "_greeter"\n' > "$CASE_DIR/etc/greetd.toml"
run_case $'1\n1\n1\ny\nn\ny'
assert_contains "$CASE_DIR/etc/greetd.toml" '^vt = 7$' # greetd does not start without one.
new_case greetd_on_agetty_tty
mkdir "$CASE_DIR/sv/agetty-tty1"
ln -s "$CASE_DIR/sv/agetty-tty1" "$CASE_DIR/services/agetty-tty1"
printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "%s"\nuser = "_greeter"\n' "$CASE_DIR/bin/noctalia-greeter-session" > "$CASE_DIR/etc/greetd.toml"
cp "$CASE_DIR/etc/greetd.toml" "$CASE_DIR/greetd-original"
run_case $'1\n1\n1\ny\nn\ny'
cmp "$CASE_DIR/greetd-original" "$CASE_DIR/etc/greetd.toml" || fail 'changed an existing greetd configuration'
assert_link "$CASE_DIR/services/agetty-tty1" "$CASE_DIR/sv/agetty-tty1"
assert_contains "$CASE_DIR/run.log" 'agetty-tty1'
# Only one login manager can run, so an enabled one is kept.
new_case other_display_manager
ln -s "$CASE_DIR/sv/sddm" "$CASE_DIR/services/sddm"
run_case $'1\n1\n1\n3\n\ny\nn\ny'
assert_package noctalia
assert_absent "$CASE_DIR/services/greetd"
assert_absent "$CASE_DIR/etc/greetd.toml"
assert_link "$CASE_DIR/services/sddm" "$CASE_DIR/sv/sddm"
for pkg in noctalia-greeter tuigreet greetd; do assert_no_package "$pkg"; done
[[ "$(grep -c 'sddm is already enabled' "$CASE_DIR/run.log")" == 2 ]] || fail 'accepted a second login manager'
assert_contains "$CASE_DIR/run.log" 'Enter = keep sddm$'
assert_contains "$CASE_DIR/run.log" 'Greeter: +unchanged \(sddm\)$'
assert_contains "$CASE_DIR/run.log" 'Log in at sddm'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^ +Option "XkbLayout" "es"$' # The keyboard is for this login screen too.
assert_not_contains "$CASE_DIR/run.log" 'Log in at Noctalia Greeter'
new_case noctalia_existing_repo
printf '# existing\nrepository=https://universalrepo.pages.dev/void\n' > "$CASE_DIR/etc/other.conf"
run_case $'1\n1\n1\nn\ny'
assert_package noctalia
assert_contains "$CASE_DIR/run.log" 'Repository: +unchanged$'
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_not_contains "$CASE_DIR/run.log" 'Add this third-party repository'
new_case noctalia_custom_repo_target
printf '# custom repository\n' > "$CASE_DIR/etc/universalrepository.conf"
run_case $'1\n1\n1\n\nn\ny'
assert_contains "$CASE_DIR/etc/universalrepository.conf" '^# custom repository$'
assert_no_package noctalia

new_case noctalia_legacy_repo
printf 'repository=https://repo.voiders.dev\n' > "$CASE_DIR/etc/noctalia.conf"
run_case $'1\n1\n1\n\nn\ny'
assert_no_package noctalia
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_contains "$CASE_DIR/etc/noctalia.conf" '^repository=https://repo.voiders.dev$'
assert_contains "$CASE_DIR/run.log" 'Legacy repo.voiders.dev entry found'
assert_not_contains "$CASE_DIR/run.log" 'Add this third-party repository'

new_case noctalia_repo_unreachable
UNIVERSAL_REPO=unreachable
run_case $'1\n1\n1\ny\nn\ny'
assert_package niri
assert_package kitty
assert_no_package noctalia
assert_no_package noctalia-greeter
assert_absent "$CASE_DIR/services/greetd"
assert_not_contains "$CASE_DIR/home/.config/niri/config.kdl" 'spawn-at-startup "noctalia"'
assert_contains "$CASE_DIR/run.log" 'noctalia unavailable'

new_case noctalia_existing_repo_unreachable
UNIVERSAL_REPO=unreachable
printf 'repository=https://universalrepo.pages.dev/void\n' > "$CASE_DIR/etc/other.conf"
run_case $'1\n1\n1\nn\ny'
assert_package kitty
assert_no_package noctalia
assert_no_package noctalia-greeter

# Already installed packages do not need the repository on a repeated run.
new_case noctalia_installed_repo_unreachable
run_case $'1\n1\n1\ny\nn\ny'
snapshot > "$CASE_DIR/before"
UNIVERSAL_REPO=unreachable
run_case $'1\n1\n1\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'offline repeat changed files'
assert_contains "$CASE_DIR/run.log" 'Noctalia Greeter configured'

new_case noctalia_key_accepted
UNIVERSAL_REPO=unapproved
run_case $'1\n1\n1\ny\nn\ny\ny'
[[ "$(head -1 "$CASE_DIR/actions")" == 'xbps-install -S' ]] || fail 'the key question must come before the downloads'
assert_package noctalia
assert_contains "$CASE_DIR/etc/universalrepository.conf" '^repository=https://universalrepo.pages.dev/void$'

new_case noctalia_key_rejected
UNIVERSAL_REPO=unapproved
run_case $'1\n1\n1\ny\nn\ny\nn'
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_package niri
assert_package kitty
assert_no_package noctalia
assert_absent "$CASE_DIR/services/greetd"

# An earlier version stopped here and left its repository behind, which blocks XBPS.
new_case noctalia_existing_repo_key_rejected
UNIVERSAL_REPO=unapproved
printf 'repository=https://universalrepo.pages.dev/void\n' > "$CASE_DIR/etc/other.conf"
run_case $'1\n1\n1\nn\ny\nn\ny' apply 1 # Stops at the first refusal instead of asking again.
[[ ! -s "$CASE_DIR/packages" ]] || fail 'installed packages with an unusable repository'
assert_contains "$CASE_DIR/etc/other.conf" '^repository=https://universalrepo.pages.dev/void$'
assert_contains "$CASE_DIR/run.log" 'XBPS cannot use .*/other.conf'

# XBPS asks for a pending key on stdin, which may be the piped script.
new_case noctalia_existing_repo_key_accepted
UNIVERSAL_REPO=unapproved
printf 'repository=https://universalrepo.pages.dev/void\n' > "$CASE_DIR/etc/other.conf"
run_case $'1\n1\n1\nn\ny\ny'
assert_package noctalia

new_case noctalia_both_repos
printf 'repository=https://universalrepo.pages.dev/void\n' > "$CASE_DIR/etc/aaa.conf"
printf 'repository=https://repo.voiders.dev\n' > "$CASE_DIR/etc/zzz.conf"
run_case $'1\n1\n1\n\nn\ny'
assert_no_package noctalia
assert_contains "$CASE_DIR/run.log" 'Legacy repo.voiders.dev entry found'
assert_absent "$CASE_DIR/etc/universalrepository.conf"

new_case noctalia_existing_repo_slash
printf 'repository=https://universalrepo.pages.dev/void/ # existing\n' > "$CASE_DIR/etc/other.conf"
run_case $'1\n1\n1\nn\ny'
assert_package noctalia
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_not_contains "$CASE_DIR/run.log" 'Add this third-party repository'

new_case noctalia_existing_repo_sourceforge
printf 'repository=https://sourceforge.net/projects/universalrepository/files/void\n' > "$CASE_DIR/etc/other.conf"
run_case $'1\n1\n1\nn\ny'
assert_package noctalia
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_not_contains "$CASE_DIR/run.log" 'Add this third-party repository'

new_case noctalia_masked_legacy_repo
printf 'repository=https://repo.voiders.dev\n' > "$CASE_DIR/system-repos/community.conf"
printf '# disabled\n' > "$CASE_DIR/etc/community.conf"
run_case $'1\n1\n1\ny\nn\ny'
assert_package noctalia
assert_contains "$CASE_DIR/etc/universalrepository.conf" '^repository=https://universalrepo.pages.dev/void$'

new_case umbriel_accept
run_case $'3\n1\n1\ny\nn\ny'
for pkg in umbriel xdg-desktop-portal-umbriel noctalia noctalia-greeter greetd dejavu-fonts-ttf kitty fuzzel; do assert_package "$pkg"; done
for pkg in niri sway kde-plasma xdg-desktop-portal-gnome xdg-desktop-portal-wlr xdg-desktop-portal-kde; do assert_no_package "$pkg"; done
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^files = \["/usr/share/umbriel/config.toml"\]$'
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" "^autostart = \[\"$LAUNCHER\", \"noctalia\"\]\$"
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^layout = "es"$'
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^"Mod\+Shift\+E" = .*"spawn fuzzel"'
assert_not_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^"(Mod|XF86.*)" =' # Packaged ones open Noctalia.
assert_contains "$CASE_DIR/actions" 'chown tester: .*/umbriel/config.toml$'
assert_absent "$CASE_DIR/home/.config/niri"
assert_absent "$CASE_DIR/sessions/umbriel.desktop" # start-umbriel starts its own user bus.
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = ".*/noctalia-greeter-session"$'
assert_link "$CASE_DIR/services/greetd" "$CASE_DIR/sv/greetd"
assert_contains "$CASE_DIR/run.log" 'Umbriel \+ Noctalia selected'
assert_not_contains "$CASE_DIR/run.log" 'Niri \+ Noctalia selected'
snapshot > "$CASE_DIR/before"
run_case $'3\n1\n1\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'Umbriel repeat changed files'

# Umbriel exists only in UniversalRepository: without it there is nothing left, so choose again.
new_case umbriel_reject
run_case $'3\n1\n1\nn\n2\n\n\nn\ny'
assert_package sway
assert_no_package umbriel
assert_no_package noctalia
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_contains "$CASE_DIR/run.log" 'Nothing left to install'
assert_contains "$CASE_DIR/run.log" 'Window managers: +Sway$'

new_case umbriel_repo_unreachable
UNIVERSAL_REPO=unreachable
run_case $'3\n1\n1\ny\nn\ny' apply 1
[[ ! -s "$CASE_DIR/packages" ]] || fail 'installed packages without any desktop left'
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_contains "$CASE_DIR/run.log" 'Error: .*nothing left to install'
assert_not_contains "$CASE_DIR/run.log" 'Setup completed'

new_case umbriel_reject_with_sway
run_case $'2 3\n1\n1\nn\n\nn\ny'
assert_package sway
assert_no_package umbriel
assert_no_package xdg-desktop-portal-umbriel
assert_absent "$CASE_DIR/home/.config/umbriel"
assert_contains "$CASE_DIR/run.log" 'Umbriel skipped'
assert_not_contains "$CASE_DIR/run.log" 'Umbriel \+ Noctalia selected'
assert_contains "$CASE_DIR/run.log" 'Window managers: +Sway$'

new_case umbriel_unavailable
UNAVAILABLE_PACKAGE=umbriel
run_case $'1 3\n1\n1\ny\nn\ny'
assert_package noctalia
assert_no_package umbriel
assert_no_package xdg-desktop-portal-umbriel
assert_absent "$CASE_DIR/home/.config/umbriel"
assert_contains "$CASE_DIR/run.log" 'Umbriel skipped'
assert_contains "$CASE_DIR/run.log" 'Niri \+ Noctalia selected'

new_case umbriel_pulseaudio_existing
echo pulseaudio > "$CASE_DIR/packages"
run_case $'3\n1\n1\ny\nn\ny'
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^autostart = \["noctalia"\]$'

# Window manager and environment are independent choices.
new_case niri_and_umbriel_with_noctalia
run_case $'1 3\n1\n1\ny\nn\ny'
for pkg in niri umbriel xdg-desktop-portal-umbriel noctalia noctalia-greeter greetd; do assert_package "$pkg"; done
for pkg in sway kde-plasma; do assert_no_package "$pkg"; done
assert_contains "$CASE_DIR/home/.config/niri/config.kdl" '^spawn-at-startup "noctalia" "--daemon"$'
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" "^autostart = \[\"$LAUNCHER\", \"noctalia\"\]\$"
assert_contains "$CASE_DIR/run.log" 'GPU: +Intel Corporation UHD Graphics 620$'
assert_contains "$CASE_DIR/run.log" 'Window managers: +Niri, Umbriel$'
assert_contains "$CASE_DIR/run.log" 'Environment: +Noctalia$'
assert_contains "$CASE_DIR/run.log" 'Greeter: +Noctalia Greeter$'
assert_contains "$CASE_DIR/run.log" 'Repository: +adds UniversalRepository$'
assert_contains "$CASE_DIR/run.log" 'Network: +unchanged$'
assert_contains "$CASE_DIR/run.log" 'Niri \+ Noctalia selected'
assert_contains "$CASE_DIR/run.log" 'Umbriel \+ Noctalia selected'

new_case niri_without_noctalia
run_case $'1\n\n\nn\ny'
assert_package niri
assert_package dejavu-fonts-ttf # Neither Niri, Kitty nor Fuzzel brings a text font.
for pkg in noctalia noctalia-greeter greetd; do assert_no_package "$pkg"; done
assert_not_contains "$CASE_DIR/run.log" 'Add this third-party repository'
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_not_contains "$CASE_DIR/home/.config/niri/config.kdl" 'noctalia'
assert_contains "$CASE_DIR/run.log" 'Environment: +none$'
assert_contains "$CASE_DIR/run.log" 'Greeter: +none$'
assert_contains "$CASE_DIR/run.log" '^ +dbus-run-session niri --session$' # How to start it from the console.
assert_not_contains "$CASE_DIR/run.log" '^ +(dbus-run-session sway|start-umbriel)'
assert_contains "$CASE_DIR/sessions/niri.desktop" '^Exec=dbus-run-session /usr/bin/niri --session$' # For a greeter added later.
assert_absent "$CASE_DIR/etc/X11"

new_case sway_with_noctalia
run_case $'2\n1\n1\ny\nn\ny'
for pkg in sway noctalia noctalia-greeter greetd; do assert_package "$pkg"; done
assert_contains "$CASE_DIR/home/.config/sway/config" '^exec noctalia$'
assert_contains "$CASE_DIR/home/.config/sway/config" '^bar bar-0 mode invisible$' # The bar of /etc/sway/config.
assert_contains "$CASE_DIR/sessions/sway.desktop" '^Exec=dbus-run-session /usr/bin/sway$'
assert_contains "$CASE_DIR/run.log" 'Sway \+ Noctalia selected'
snapshot > "$CASE_DIR/before"
run_case $'2\n1\n1\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'Sway + Noctalia repeat changed files'

new_case umbriel_without_noctalia
run_case $'3\n\n\ny\nn\ny'
for pkg in umbriel xdg-desktop-portal-umbriel fuzzel wireplumber dejavu-fonts-ttf; do assert_package "$pkg"; done
for pkg in noctalia noctalia-greeter greetd; do assert_no_package "$pkg"; done
assert_absent "$CASE_DIR/services/greetd"
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" "^autostart = \[\"$LAUNCHER\"\]\$"
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^"Mod" = "spawn fuzzel"$'
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^"XF86AudioRaiseVolume" = .*"spawn wpctl set-volume '
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^"XF86AudioLowerVolume" = .*"spawn wpctl set-volume '
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^"XF86AudioMute" = .*"spawn wpctl set-mute '
assert_not_contains "$CASE_DIR/home/.config/umbriel/config.toml" 'noctalia'
assert_contains "$CASE_DIR/run.log" 'Umbriel selected'
snapshot > "$CASE_DIR/before"
run_case $'3\n\n\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'Umbriel without Noctalia repeat changed files'

# Existing configurations are never edited, so adding Noctalia later must say how to start it.
new_case noctalia_added_later
run_case $'1 2 3\n\n\ny\nn\ny'
find "$CASE_DIR/home/.config"/{niri,sway,umbriel} -type f -exec sha256sum {} + > "$CASE_DIR/configs"
run_case $'1 2 3\n1\n1\nn\ny'
sha256sum --quiet -c "$CASE_DIR/configs" || fail 'edited an existing configuration'
assert_package noctalia
for file in niri/config.kdl sway/config umbriel/config.toml; do assert_contains "$CASE_DIR/run.log" "/$file does not mention Noctalia"; done
assert_contains "$CASE_DIR/run.log" '^    spawn-at-startup "noctalia" "--daemon"$'
assert_contains "$CASE_DIR/run.log" '^    exec noctalia$'
assert_contains "$CASE_DIR/run.log" "^    autostart = \[\"$LAUNCHER\", \"noctalia\"\]"

new_case noctalia_already_started
run_case $'1 2 3\n1\n1\ny\nn\ny'
run_case $'1 2 3\n1\n1\nn\ny'
assert_not_contains "$CASE_DIR/run.log" 'does not mention Noctalia'

new_case umbriel_noctalia_unavailable
UNAVAILABLE_PACKAGE=noctalia
run_case $'3\n1\n\ny\nn\ny'
assert_package umbriel
assert_no_package noctalia
assert_contains "$CASE_DIR/etc/universalrepository.conf" '^repository=https://universalrepo.pages.dev/void$'
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^"Mod" = "spawn fuzzel"$'
assert_contains "$CASE_DIR/run.log" '^ +start-umbriel$'

new_case noctalia_left_without_window_manager
UNAVAILABLE_PACKAGE=umbriel
run_case $'3\n1 2\n\ny\nn\ny'
assert_package kde-plasma
assert_no_package umbriel
assert_no_package noctalia
assert_absent "$CASE_DIR/etc/universalrepository.conf" # Nothing installed uses it.
assert_contains "$CASE_DIR/run.log" 'No window manager left for Noctalia'

# The greeter is independent of the other choices and limited to one.
new_case greeter_only_one
run_case $'1\n\n1 3\n3\nn\ny'
assert_contains "$CASE_DIR/run.log" 'Choose only one'
for pkg in greetd tuigreet; do assert_package "$pkg"; done
for pkg in noctalia-greeter sddm; do assert_no_package "$pkg"; done
assert_link "$CASE_DIR/services/greetd" "$CASE_DIR/sv/greetd"
assert_absent "$CASE_DIR/services/sddm"
assert_contains "$CASE_DIR/run.log" 'Greeter: +tuigreet$'
assert_not_contains "$CASE_DIR/run.log" 'Add this third-party repository'

# A login manager would cover the terminal before the summary, which asks for a reboot.
for greeter in 1:greetd 2:sddm 3:greetd; do
    svc="${greeter#*:}"
    new_case "greeter_waits_for_reboot_${greeter%:*}"
    LANGUAGE=2
    printf 'repository=https://universalrepo.pages.dev/void\n' > "$CASE_DIR/system-repos/community.conf"
    answers="$(printf '1\n\n%s\nn\ns' "${greeter%:*}")"
    run_case "$answers"
    assert_link "$CASE_DIR/services/$svc" "$CASE_DIR/sv/$svc"
    [[ "$(cat "$CASE_DIR/runsv" 2>/dev/null)" == "$svc waits" ]] || fail "$svc started during the installation"
    assert_absent "$CASE_DIR/sv/$svc/down" # Otherwise it would not start at the next boot either.
    assert_not_contains "$CASE_DIR/run.log" 'down de runit'
    run_case "$answers"
    [[ "$(cat "$CASE_DIR/runsv")" == "$svc waits" ]] || fail "a second run touched $svc"
done

new_case greeter_down_flag_kept
: > "$CASE_DIR/sv/greetd/down"
run_case $'1\n\n3\nn\ny'
assert_link "$CASE_DIR/services/greetd" "$CASE_DIR/sv/greetd"
assert_contains "$CASE_DIR/run.log" 'greetd has a runit down flag; preserved'
[[ -f "$CASE_DIR/sv/greetd/down" ]] || fail "removed the user's down flag"

# Neither a missing runsvdir nor an interruption may leave the login manager disabled.
new_case greeter_without_runsvdir
FAIL_SV=1
run_case $'1\n\n3\nn\ny'
assert_link "$CASE_DIR/services/greetd" "$CASE_DIR/sv/greetd"
assert_absent "$CASE_DIR/sv/greetd/down"
new_case greeter_wait_interrupted
INTERRUPT=1
run_case $'1\n\n3\nn\ny' apply 143
for _ in {1..30}; do [[ -e "$CASE_DIR/sv/greetd/down" ]] || break; sleep 0.1; done # It outlives the script briefly.
assert_absent "$CASE_DIR/sv/greetd/down"

# tuigreet shows the same session once per directory, so it only gets the packaged ones.
new_case greeter_tuigreet
run_case $'1 2\n\n3\nn\ny'
assert_contains "$CASE_DIR/etc/greetd.toml" "^command = \"/usr/bin/tuigreet .*--sessions $CASE_DIR/system-sessions --session-wrapper dbus-run-session "
# As the greeter user, tuigreet's own "shutdown" would fail.
assert_contains "$CASE_DIR/etc/greetd.toml" "--power-shutdown 'loginctl poweroff' --power-reboot 'loginctl reboot'\"$"
assert_contains "$CASE_DIR/etc/greetd.toml" '^user = "_greeter"$'
assert_contains "$CASE_DIR/etc/greetd.toml" '^vt = 7$'
assert_contains "$CASE_DIR/run.log" 'Log in at tuigreet .*F3'
assert_absent "$CASE_DIR/etc/X11"
assert_absent "$CASE_DIR/etc/rc.conf" # Void always has it, so its absence is not this script's to fix.
assert_contains "$CASE_DIR/run.log" 'console keeps its keyboard \(us\).*KEYMAP=es in .*/rc.conf'
snapshot > "$CASE_DIR/before"
run_case $'1 2\n\n3\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'tuigreet repeat changed files'

new_case greeter_sddm
run_case $'1\n2\n2\nn\ny'
for pkg in sddm xorg-minimal niri kde-plasma elogind; do assert_package "$pkg"; done # SDDM draws with Xorg.
for pkg in greetd tuigreet noctalia-greeter; do assert_no_package "$pkg"; done
assert_link "$CASE_DIR/services/sddm" "$CASE_DIR/sv/sddm"
assert_absent "$CASE_DIR/services/greetd"
assert_absent "$CASE_DIR/etc/greetd.toml"
assert_contains "$CASE_DIR/sessions/niri.desktop" '^Exec=dbus-run-session /usr/bin/niri --session$'
assert_contains "$CASE_DIR/run.log" 'Greeter: +SDDM$'
assert_contains "$CASE_DIR/run.log" 'Log in at SDDM'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^ +MatchIsKeyboard "on"$'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^ +Option "XkbLayout" "es"$'
assert_contains "$CASE_DIR/run.log" 'Login screen keyboard: Spanish \(Spain\).*/00-keyboard.conf'
snapshot > "$CASE_DIR/before"
run_case $'1\n2\n2\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'SDDM repeat changed files'

# Someone already chose a layout. Xorg ignores case and underscores in option names.
for kept in 'xorg.conf.d/30-keyboard.conf Option "XkbLayout" "fr"' 'xorg.conf option  "xkb_layout" "fr"'; do
    file="${kept%% *}"
    new_case "greeter_keyboard_kept_${file//[^a-z0-9]/_}"
    mkdir -p "$CASE_DIR/etc/X11/xorg.conf.d"
    printf 'Section "InputClass"\n\t%s\nEndSection\n' "${kept#* }" > "$CASE_DIR/etc/X11/$file"
    run_case $'1\n\n2\nn\ny'
    assert_absent "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf"
    assert_contains "$CASE_DIR/etc/X11/$file" '"fr"$'
    assert_contains "$CASE_DIR/run.log" "login screen keeps the keyboard set in .*/$file"
    assert_link "$CASE_DIR/services/sddm" "$CASE_DIR/sv/sddm"
done

new_case greeter_keyboard_commented_out
mkdir -p "$CASE_DIR/etc/X11/xorg.conf.d"
printf '#   Option "XkbLayout" "fr"\n' > "$CASE_DIR/etc/X11/xorg.conf.d/30-keyboard.conf"
run_case $'1\n\n2\nn\ny'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^ +Option "XkbLayout" "es"$'

new_case greeter_keyboard_other_file
mkdir -p "$CASE_DIR/etc/X11/xorg.conf.d"
echo '# mine' > "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf"
run_case $'1\n\n2\nn\ny'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^# mine$'
assert_contains "$CASE_DIR/run.log" 'Preserving existing configuration.*00-keyboard.conf'
assert_not_contains "$CASE_DIR/run.log" 'Login screen keyboard:'

# One answer sets the same keyboard for the desktops, the login screen and the console.
new_case keyboard_everywhere
KEYBOARD=2
printf '# Keymap to load, see loadkeys(8).\n#KEYMAP="es"\n\n#FONT="lat9w-16"\n' > "$CASE_DIR/etc/rc.conf"
chmod 640 "$CASE_DIR/etc/rc.conf"
run_case $'1 2 3\n2\n2\ny\nn\ny'
assert_contains "$CASE_DIR/run.log" 'Keyboard: +Spanish \(Latin America\)$'
assert_contains "$CASE_DIR/home/.config/niri/config.kdl" '^ +layout "latam"$'
assert_contains "$CASE_DIR/home/.config/sway/config" '^input type:keyboard xkb_layout latam$'
assert_contains "$CASE_DIR/home/.config/umbriel/config.toml" '^layout = "latam"$'
assert_contains "$CASE_DIR/home/.config/kxkbrc" '^LayoutList=latam$'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^ +Option "XkbLayout" "latam"$'
printf '# Keymap to load, see loadkeys(8).\nKEYMAP=la-latin1\n\n#FONT="lat9w-16"\n' | cmp - "$CASE_DIR/etc/rc.conf" || fail 'rc.conf: only KEYMAP should change'
[[ "$(stat -c %a "$CASE_DIR/etc/rc.conf")" == 640 ]] || fail 'rc.conf lost its permissions'
assert_contains "$CASE_DIR/run.log" 'Symbols in your password may be on other keys'
snapshot > "$CASE_DIR/before"
run_case $'1 2 3\n2\n2\nn\ny'
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'the same keyboard changed files again'
assert_not_contains "$CASE_DIR/run.log" 'keeps its keyboard|Symbols in your password'

# Each option: its XKB layout and its console keymap.
for expected in 1:es:es 2:latam:la-latin1 3:us:us 4:gb:uk 5:fr:fr 6:de:de 7:it:it 8:pt:pt-latin1 9:br:br-abnt2; do
    IFS=: read -r number layout keymap <<< "$expected"
    new_case "keyboard_option_$number"
    KEYBOARD="$number"
    if [[ "$keymap" == us ]]; then echo 'KEYMAP="es"'; else echo 'KEYMAP="us"'; fi > "$CASE_DIR/etc/rc.conf"
    run_case $'2\n\n\nn\ny'
    assert_contains "$CASE_DIR/home/.config/sway/config" "^input type:keyboard xkb_layout $layout$"
    [[ "$(cat "$CASE_DIR/etc/rc.conf")" == "KEYMAP=$keymap" ]] || fail "wrong console keymap for option $number"
done

# Niri's usual shortcuts. It compares the key without Shift or AltGr (Mod5), so some depend on the
# keyboard. "lacks" are the keys of its default shortcuts that the keyboard does not have.
while read -r number lacks help left right expel narrower wider digits; do
    new_case "niri_shortcuts_$number"
    KEYBOARD="$number"
    run_case $'1\n\n\nn\ny'
    save_shortcuts
    assert_shortcut "Mod+Shift+$help" 'show-hotkey-overlay'
    assert_shortcut "Mod+$left" 'consume-or-expel-window-left'
    assert_shortcut "Mod+$right" 'consume-or-expel-window-right'
    assert_shortcut "Mod+$expel" 'expel-window-from-column'
    assert_shortcut "Mod+$narrower" 'set-column-width "-10%"'
    assert_shortcut "Mod+$wider" 'set-column-width "+10%"'
    assert_shortcut "Mod+Shift+$narrower" 'set-window-height "-10%"'
    assert_shortcut "Mod+Shift+$wider" 'set-window-height "+10%"'
    read -ra keys <<< "$digits"
    for workspace in {1..9}; do
        assert_shortcut "Mod+${keys[workspace - 1]}" "focus-workspace $workspace"
        assert_shortcut "Mod+Ctrl+${keys[workspace - 1]}" "move-column-to-workspace $workspace"
    done
    if grep -Ei "\+($lacks) " "$CASE_DIR/shortcuts"; then fail "keys that keyboard $number does not have"; fi
done <<'EOF_KEYS'
1 slash|equal|bracketleft|bracketright apostrophe Mod5+dead_grave Mod5+plus Period Minus plus 1 2 3 4 5 6 7 8 9
2 slash|equal|bracketleft|bracketright apostrophe braceleft braceright Period Minus plus 1 2 3 4 5 6 7 8 9
3 none Slash BracketLeft BracketRight Period Minus Equal 1 2 3 4 5 6 7 8 9
4 none Slash BracketLeft BracketRight Period Minus Equal 1 2 3 4 5 6 7 8 9
5 slash|period|bracketleft|bracketright|[1-9] comma Mod5+parenleft Mod5+parenright semicolon parenright Equal ampersand eacute quotedbl apostrophe parenleft minus egrave underscore ccedilla
6 slash|equal|bracketleft|bracketright ssharp Mod5+8 Mod5+9 Period Minus plus 1 2 3 4 5 6 7 8 9
7 slash|equal|bracketleft|bracketright apostrophe Mod5+egrave Mod5+plus Period Minus plus 1 2 3 4 5 6 7 8 9
8 slash|equal|bracketleft|bracketright apostrophe Mod5+8 Mod5+9 Period Minus plus 1 2 3 4 5 6 7 8 9
9 none Slash BracketLeft BracketRight Period Minus Equal 1 2 3 4 5 6 7 8 9
EOF_KEYS

# The same on every keyboard. The ones this script always had are kept: Mod+Shift+E opens Fuzzel.
new_case niri_shortcuts
run_case $'1\n\n\nn\ny'
save_shortcuts
while read -r shortcut action; do assert_shortcut "$shortcut" "$action"; done <<'EOF_SHORTCUTS'
Mod+Return spawn "kitty"
Mod+Shift+E spawn "fuzzel"
Mod+D spawn "fuzzel"
Mod+Q close-window
Ctrl+Alt+Delete quit
Mod+Left focus-column-left
Mod+Right focus-column-right
Mod+Up focus-window-up
Mod+Down focus-window-down
Mod+Ctrl+Left move-column-left
Mod+Ctrl+Right move-column-right
Mod+Ctrl+Up move-window-up
Mod+Ctrl+Down move-window-down
Mod+Page_Down focus-workspace-down
Mod+Page_Up focus-workspace-up
Mod+Ctrl+Page_Down move-column-to-workspace-down
Mod+Ctrl+Page_Up move-column-to-workspace-up
Mod+Shift+Left focus-monitor-left
Mod+Shift+Ctrl+Left move-column-to-monitor-left
Mod+Comma consume-window-into-column
Mod+R switch-preset-column-width
Mod+F maximize-column
Mod+Shift+F fullscreen-window
Mod+V toggle-window-floating
Mod+Shift+V switch-focus-between-floating-and-tiling
Mod+O toggle-overview
Print screenshot
XF86AudioRaiseVolume spawn "wpctl" "set-volume" "-l" "1" "@DEFAULT_AUDIO_SINK@" "5%+"
XF86AudioLowerVolume spawn "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%-"
XF86AudioMute spawn "wpctl" "set-mute" "@DEFAULT_AUDIO_SINK@" "toggle"
EOF_SHORTCUTS
# Without Noctalia nothing here handles these.
assert_not_contains "$CASE_DIR/shortcuts" 'XF86(MonBrightness|AudioPlay)|playerctl|brightnessctl|alacritty|swaylock'

# With it, they go through Noctalia, as in Umbriel, so that it shows its indicators.
new_case niri_shortcuts_noctalia
run_case $'1\n1\n\ny\nn\ny'
save_shortcuts
while read -r shortcut action; do assert_shortcut "$shortcut" "$action"; done <<'EOF_SHORTCUTS'
Mod+Return spawn "kitty"
Mod+Left focus-column-left
Ctrl+Alt+Delete quit
XF86AudioRaiseVolume spawn "noctalia" "msg" "volume-up"
XF86AudioLowerVolume spawn "noctalia" "msg" "volume-down"
XF86AudioMute spawn "noctalia" "msg" "volume-mute"
XF86AudioMicMute spawn "noctalia" "msg" "mic-mute"
XF86AudioPlay spawn "noctalia" "msg" "media" "toggle"
XF86AudioNext spawn "noctalia" "msg" "media" "next"
XF86AudioPrev spawn "noctalia" "msg" "media" "previous"
XF86MonBrightnessUp spawn "noctalia" "msg" "brightness-up"
XF86MonBrightnessDown spawn "noctalia" "msg" "brightness-down"
EOF_SHORTCUTS
assert_not_contains "$CASE_DIR/shortcuts" wpctl

# Earlier versions wrote only three. Their file is kept, and the script says how to get the rest.
new_case niri_shortcuts_older_version
mkdir -p "$CASE_DIR/home/.config/niri"
config="$CASE_DIR/home/.config/niri/config.kdl"
printf '// focus-column-left\nlayout {\n    focus-ring { width 2; }\n}\nbinds {\n    Mod+Return { spawn "kitty"; }\n    Mod+Q { close-window; }\n    Mod+Shift+E { spawn "fuzzel"; }\n}\n' > "$config"
cp "$config" "$CASE_DIR/older"
run_case $'1\n\n\nn\ny'
cmp "$CASE_DIR/older" "$config" || fail 'changed an existing Niri configuration'
save_summary # The warnings are repeated there.
assert_contains "$CASE_DIR/summary" '/niri/config.kdl has no shortcuts to move between windows'
assert_contains "$CASE_DIR/summary" "^ +mv -i $config $config.old$"
mv "$config" "$config.old"
run_case $'1\n\n\nn\ny'
save_shortcuts
assert_shortcut Mod+Left focus-column-left
run_case $'1\n\n\nn\ny'
assert_not_contains "$CASE_DIR/run.log" 'has no shortcuts'
echo 'include "my-shortcuts.kdl"' > "$config" # They may be in another file.
run_case $'1\n\n\nn\ny'
assert_not_contains "$CASE_DIR/run.log" 'has no shortcuts'

# Enter keeps the console's keyboard. Without one, or with the default one, the language decides.
number=0
while IFS='|' read -r language before layout after; do
    number=$((number + 1))
    new_case "keyboard_default_$number"
    LANGUAGE="$language"
    KEYBOARD=''
    printf '%s\n' "$before" > "$CASE_DIR/etc/rc.conf"
    run_case $'2\n\n\nn\ny'
    assert_contains "$CASE_DIR/home/.config/sway/config" "^input type:keyboard xkb_layout $layout$"
    [[ "$(cat "$CASE_DIR/etc/rc.conf")" == "$after" ]] || fail "unexpected console keymap: $(cat "$CASE_DIR/etc/rc.conf")"
done <<'EOS'
1|#KEYMAP="es"|us|#KEYMAP="es"
2|#KEYMAP="es"|es|KEYMAP=es
2|KEYMAP=us|es|KEYMAP=es
1|KEYMAP=la-latin1|latam|KEYMAP=la-latin1
1|KEYMAP="de-latin1-nodeadkeys" # mine|de|KEYMAP="de-latin1-nodeadkeys" # mine
2|KEYMAP='uk'|gb|KEYMAP='uk'
2|KEYMAP=dvorak|es|KEYMAP=dvorak
1|KEYMAP=fr_CH|us|KEYMAP=fr_CH
EOS
assert_contains "$CASE_DIR/run.log" 'console keeps its keyboard \(fr_CH\).*KEYMAP=us in .*/rc.conf'

new_case keyboard_asked_again
KEYBOARD=$'es\n1 2\n5'
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" '"es" is not an option'
assert_contains "$CASE_DIR/run.log" 'Choose only one'
assert_contains "$CASE_DIR/run.log" 'Keyboard: +French$'

# Without a KEYMAP line it is added, even if the last line lacks its newline.
new_case console_keymap_added
printf 'HARDWARECLOCK="UTC"' > "$CASE_DIR/etc/rc.conf"
run_case $'2\n\n\nn\ny'
printf 'HARDWARECLOCK="UTC"\nKEYMAP=es\n' | cmp - "$CASE_DIR/etc/rc.conf" || fail 'KEYMAP not added correctly'

new_case console_keymap_linked
echo 'KEYMAP=us' > "$CASE_DIR/etc/my-rc.conf"
ln -s my-rc.conf "$CASE_DIR/etc/rc.conf"
run_case $'2\n\n\nn\ny'
assert_link "$CASE_DIR/etc/rc.conf" my-rc.conf
assert_contains "$CASE_DIR/etc/my-rc.conf" '^KEYMAP=us$'
assert_contains "$CASE_DIR/run.log" 'console keeps its keyboard \(us\)'

# Choosing another keyboard later changes the system, but the user's files are only explained.
new_case keyboard_changed_later
echo 'KEYMAP=us' > "$CASE_DIR/etc/rc.conf"
run_case $'1 2 3\n2\n2\ny\nn\ny'
cp -a "$CASE_DIR/home" "$CASE_DIR/home-before"
KEYBOARD=6
run_case $'1 2 3\n2\n2\nn\ny'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^ +Option "XkbLayout" "de"$'
assert_contains "$CASE_DIR/etc/rc.conf" '^KEYMAP=de$'
diff -r "$CASE_DIR/home-before" "$CASE_DIR/home" || fail 'changed an existing user configuration'
save_summary
for file in niri/config.kdl sway/config umbriel/config.toml kxkbrc; do
    assert_contains "$CASE_DIR/run.log" "→ .*/$file keeps its keyboard. For German, set:"
    assert_contains "$CASE_DIR/summary" "^  → .*/$file keeps its keyboard. For German, set:"
done
# Niri and Umbriel reject a repeated section, so the line says which one it belongs to.
for line in 'layout "de" // input > keyboard > xkb' 'input type:keyboard xkb_layout de' 'layout = "de" # \[input.keyboard\]' 'LayoutList=de'; do
    assert_contains "$CASE_DIR/run.log" "^    $line$"
    assert_contains "$CASE_DIR/summary" "^      $line$"
done

# Enter keeps the login screen, but it also gets the chosen keyboard. tuigreet uses the console's.
new_case keyboard_kept_noctalia_greeter
run_case $'1\n\n1\ny\nn\ny'
KEYBOARD=6
run_case $'1\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'Greeter: +unchanged \(greetd\)$'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^ +Option "XkbLayout" "de"$'

new_case keyboard_kept_tuigreet
echo 'KEYMAP=us' > "$CASE_DIR/etc/rc.conf"
run_case $'1\n\n3\nn\ny'
KEYBOARD=6
run_case $'1\n\n\nn\ny'
assert_absent "$CASE_DIR/etc/X11"
assert_contains "$CASE_DIR/etc/rc.conf" '^KEYMAP=de$'

# An existing configuration without a layout uses the US one.
new_case keyboard_existing_configuration
mkdir -p "$CASE_DIR/home/.config"/{niri,sway}
printf 'layout {\n    gaps 16\n}\n// layout "us,es"\n' > "$CASE_DIR/home/.config/niri/config.kdl"
printf 'bindsym Mod4+e layout toggle split\ninput * xkb_layout "us,es"\n' > "$CASE_DIR/home/.config/sway/config"
run_case $'1 2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" '/niri/config.kdl keeps its keyboard'
assert_not_contains "$CASE_DIR/run.log" '/sway/config keeps its keyboard'
KEYBOARD=3
run_case $'1 2\n\n\nn\ny'
assert_not_contains "$CASE_DIR/run.log" '/(niri/config.kdl|sway/config) keeps its keyboard'

new_case keyboard_dry_run
echo '#KEYMAP="es"' > "$CASE_DIR/etc/rc.conf"
snapshot > "$CASE_DIR/before"
run_case $'2\n2\n2\nn\ny' direct-dry
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'dry-run changed the keyboard'
assert_contains "$CASE_DIR/run.log" '^\[dry-run\] .*KEYMAP=es.*/rc.conf$'
assert_contains "$CASE_DIR/run.log" '^\[dry-run\] write .*/kxkbrc$'

new_case greeter_sddm_with_turnstile
printf 'seatd\nturnstile\n' > "$CASE_DIR/packages"
ln -s "$CASE_DIR/sv/seatd" "$CASE_DIR/services/seatd"
ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
printf 'manage_rundir = yes\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf"
snapshot_session_stack > "$CASE_DIR/session-before"
run_case $'2\n\n2\nn\ny'
assert_link "$CASE_DIR/services/sddm" "$CASE_DIR/sv/sddm"
assert_no_package elogind
assert_not_contains "$CASE_DIR/run.log" 'cannot confirm manage_rundir=no'
snapshot_session_stack > "$CASE_DIR/session-after"
cmp "$CASE_DIR/session-before" "$CASE_DIR/session-after" || fail 'SDDM changed an existing seatd and turnstile stack'
echo elogind >> "$CASE_DIR/packages"
run_case $'2\n\n2\nn\ny'
assert_contains "$CASE_DIR/run.log" 'cannot confirm manage_rundir=no'

new_case greeter_noctalia_without_noctalia
run_case $'1\n\n1\ny\nn\ny'
for pkg in noctalia-greeter greetd; do assert_package "$pkg"; done
assert_no_package noctalia
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = ".*/noctalia-greeter-session"$'
assert_contains "$CASE_DIR/noctalia-greeter/greeter.toml" '^\[appearance.wallpaper\]$'
assert_contains "$CASE_DIR/etc/X11/xorg.conf.d/00-keyboard.conf" '^ +Option "XkbLayout" "es"$' # It reads Xorg's files too.
assert_absent "$CASE_DIR/home/.config/noctalia"
assert_not_contains "$CASE_DIR/home/.config/niri/config.kdl" 'noctalia'
assert_contains "$CASE_DIR/run.log" 'Repository: +adds UniversalRepository$'

# The login screen does not run as root, so it must be able to read these files whatever root's umask is.
new_case greeter_readable_files
(umask 077; run_case $'1\n\n1\ny\nn\ny')
for path in etc/X11/xorg.conf.d/00-keyboard.conf sessions/niri.desktop; do assert_contains "$CASE_DIR/$path" .; done
unreadable="$(find "$CASE_DIR"/{etc/X11,sessions} \( -type d ! -perm -005 -o -type f ! -perm -004 \))"
[[ -z "$unreadable" ]] || fail "greeter cannot read: $unreadable"

new_case greeter_repo_declined
run_case $'1\n1\n1\nn\n3\nn\ny'
assert_contains "$CASE_DIR/run.log" 'Noctalia Greeter skipped'
assert_contains "$CASE_DIR/run.log" 'Greeter: +tuigreet$'
assert_package tuigreet
for pkg in noctalia noctalia-greeter; do assert_no_package "$pkg"; done
assert_absent "$CASE_DIR/etc/universalrepository.conf"

new_case greeter_repo_unreachable
UNIVERSAL_REPO=unreachable
run_case $'1\n\n1\ny\nn\ny'
assert_package niri
assert_no_package noctalia-greeter
assert_absent "$CASE_DIR/services/greetd"
assert_absent "$CASE_DIR/etc/universalrepository.conf"
assert_contains "$CASE_DIR/run.log" '^ +dbus-run-session niri --session$'

new_case greeter_unavailable
UNAVAILABLE_PACKAGE=noctalia-greeter
run_case $'1\n1\n1\ny\nn\ny'
assert_package noctalia
assert_no_package noctalia-greeter
assert_contains "$CASE_DIR/run.log" 'Noctalia Greeter skipped'

# Both run on greetd: changing between them only replaces the command of its configuration.
new_case greeter_switched
run_case $'1\n\n3\nn\ny'
printf '\n[initial_session]\ncommand = "niri --session"\nuser = "tester"\n' >> "$CASE_DIR/etc/greetd.toml"
run_case $'1\n\n1\ny\nn\ny'
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = ".*/noctalia-greeter-session"$'
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = "niri --session"$'
assert_not_contains "$CASE_DIR/etc/greetd.toml" 'tuigreet'
run_case $'1\n\n3\nn\ny'
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = "/usr/bin/tuigreet '
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = "niri --session"$'
assert_not_contains "$CASE_DIR/etc/greetd.toml" 'noctalia'

new_case greeter_customized_tuigreet
printf '[terminal]\nvt = 7\n\n[default_session]\ncommand = "/usr/bin/tuigreet --cmd sway"\nuser = "_greeter"\n' > "$CASE_DIR/etc/greetd.toml"
cp "$CASE_DIR/etc/greetd.toml" "$CASE_DIR/greetd-original"
run_case $'1\n\n3\nn\ny'
cmp "$CASE_DIR/greetd-original" "$CASE_DIR/etc/greetd.toml" || fail 'changed a customized tuigreet command'
assert_link "$CASE_DIR/services/greetd" "$CASE_DIR/sv/greetd"
assert_contains "$CASE_DIR/run.log" 'Log in at tuigreet'
run_case $'1\n\n1\ny\nn\ny'
cmp "$CASE_DIR/greetd-original" "$CASE_DIR/etc/greetd.toml" || fail 'changed a customized greetd configuration'
assert_contains "$CASE_DIR/run.log" 'Existing greetd configuration preserved'
assert_contains "$CASE_DIR/run.log" 'Noctalia Greeter is installed but not active'
assert_contains "$CASE_DIR/run.log" 'Log in at greetd'

new_case greeter_sddm_over_greetd
run_case $'1\n\n3\nn\ny'
run_case $'1\n\n2\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'greetd is already enabled'
assert_contains "$CASE_DIR/run.log" 'Greeter: +unchanged \(greetd\)$'
assert_no_package sddm
assert_absent "$CASE_DIR/services/sddm"
assert_link "$CASE_DIR/services/greetd" "$CASE_DIR/sv/greetd"
assert_contains "$CASE_DIR/etc/greetd.toml" '^command = "/usr/bin/tuigreet '

new_case preserve_custom
mkdir -p "$CASE_DIR/home/.config"/{niri,sway,umbriel,xdg-desktop-portal,autostart,pipewire/pipewire.conf.d}
printf '// custom niri\n' > "$CASE_DIR/home/.config/niri/config.kdl"
printf '# custom sway, without the D-Bus part\nexec pipewire\n' > "$CASE_DIR/home/.config/sway/config"
printf '# custom umbriel\n' > "$CASE_DIR/home/.config/umbriel/config.toml"
printf '[preferred]\ndefault=gtk;\n' > "$CASE_DIR/home/.config/xdg-desktop-portal/niri-portals.conf"
printf '# custom pipewire\n' > "$CASE_DIR/home/.config/pipewire/pipewire.conf"
printf '# custom system pipewire\n' > "$CASE_DIR/etc/pipewire/pipewire.conf"
printf '# custom startup\n' > "$CASE_DIR/home/.config/autostart/pipewire.desktop"
printf '# custom intel\n' > "$CASE_DIR/etc/intel.sh"
printf '# custom greetd\n' > "$CASE_DIR/etc/greetd.toml"
printf '# original backup\n' > "$CASE_DIR/etc/greetd.toml.void-desktop-setup.bak"
printf '# custom greeter\n' > "$CASE_DIR/noctalia-greeter/greeter.toml"
printf 'custom wallpaper\n' > "$CASE_DIR/backgrounds/void-desktop-setup-default.jpg"
printf '# custom wireplumber\n' > "$CASE_DIR/home/.config/pipewire/pipewire.conf.d/10-wireplumber.conf"
ln -s /missing/custom-pulse.conf "$CASE_DIR/home/.config/pipewire/pipewire.conf.d/20-pipewire-pulse.conf"
ln -s /missing/custom-alsa.conf "$CASE_DIR/etc/alsa/50-pipewire.conf"
find "$CASE_DIR/home" "$CASE_DIR/etc" "$CASE_DIR/noctalia-greeter" "$CASE_DIR/backgrounds" -type f -exec sha256sum {} + > "$CASE_DIR/custom-checksums"
run_case $'1 2 3\n1 2\n1\ny\nn\ny'
sha256sum --quiet -c "$CASE_DIR/custom-checksums" || fail 'overwrote custom files'
assert_link "$CASE_DIR/home/.config/pipewire/pipewire.conf.d/20-pipewire-pulse.conf" /missing/custom-pulse.conf
assert_link "$CASE_DIR/etc/alsa/50-pipewire.conf" /missing/custom-alsa.conf
assert_contains "$CASE_DIR/run.log" 'Custom PipeWire configuration preserved'
for file in niri/config.kdl sway/config umbriel/config.toml; do assert_contains "$CASE_DIR/run.log" "/$file does not use the PipeWire launcher"; done
for line in "spawn-at-startup \"$LAUNCHER\"" "exec $LAUNCHER" "autostart = \[\"$LAUNCHER\", \"noctalia\"\] # \[general\]"; do assert_contains "$CASE_DIR/run.log" "^    $line$"; done
assert_contains "$CASE_DIR/run.log" '/sway/config does not pass its environment to D-Bus'
assert_contains "$CASE_DIR/run.log" '^    exec dbus-update-activation-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=sway$'
run_case $'1 2 3\n1 2\n1\nn\ny'
sha256sum --quiet -c "$CASE_DIR/custom-checksums" || fail 'second run overwrote custom files'

# A closed session leaves its PipeWire running, without its D-Bus bus and so without sound
# devices, and that one does not let another start. Only that one is replaced.
new_case pipewire_launcher
run_case $'2\n\n\nn\ny'
[[ -x "$LAUNCHER" ]] || fail 'the PipeWire launcher is not executable'
touch "$CASE_DIR/open-bus"
# Like the real one, it takes a moment to end, and only then does it release its lock.
env DBUS_SESSION_BUS_ADDRESS="unix:path=$CASE_DIR/closed-bus,guid=1" bash -c 'trap "sleep 0.3; exit" TERM; for _ in {1..300}; do sleep 0.1; done' &
closed=$!
env DBUS_SESSION_BUS_ADDRESS="unix:path=$CASE_DIR/open-bus,guid=1" sleep 30 &
open=$!
env -u DBUS_SESSION_BUS_ADDRESS sleep 30 &
without=$!
printf '#!/usr/bin/env bash\necho %s %s %s\n' "$closed" "$open" "$without" > "$CASE_DIR/bin/pgrep"
cat > "$CASE_DIR/bin/pipewire" <<'EOS'
#!/usr/bin/env bash
for pid in $(pgrep); do
    if kill -0 "$pid" 2>/dev/null; then echo "$pid"; fi
done > "$MOCK_ROOT/still-running"
EOS
chmod +x "$CASE_DIR/bin/pgrep" "$CASE_DIR/bin/pipewire"
rm "$CASE_DIR/bin/sleep" # The launcher really waits.
MOCK_ROOT="$CASE_DIR" PATH="$CASE_DIR/bin:$PATH" "$LAUNCHER"
kill "$open" "$without"
[[ "$(cat "$CASE_DIR/still-running")" == "$open"$'\n'"$without" ]] || fail 'the launcher did not stop only the PipeWire of the closed session'

# Versions without the launcher linked the package's file, which starts PipeWire directly.
new_case kde_autostart_of_older_version
mkdir -p "$CASE_DIR/home/.config/autostart"
ln -s "$CASE_DIR/applications/pipewire.desktop" "$CASE_DIR/home/.config/autostart/pipewire.desktop"
run_case $'\n2\n\nn\ny' dry
assert_link "$CASE_DIR/home/.config/autostart/pipewire.desktop" "$CASE_DIR/applications/pipewire.desktop"
assert_not_contains "$CASE_DIR/run.log" 'Preserving existing configuration'
run_case $'\n2\n\nn\ny'
[[ ! -L "$CASE_DIR/home/.config/autostart/pipewire.desktop" ]] || fail 'kept the link of an older version'
assert_contains "$CASE_DIR/home/.config/autostart/pipewire.desktop" "^Exec=$LAUNCHER\$"
assert_contains "$CASE_DIR/applications/pipewire.desktop" '^Exec=pipewire$'
assert_not_contains "$CASE_DIR/run.log" 'Preserving existing configuration'

new_case pulseaudio_existing
echo pulseaudio > "$CASE_DIR/packages"
run_case $'2\n\n\nn\ny'
assert_not_contains "$CASE_DIR/home/.config/sway/config" 'pipewire'
assert_absent "$LAUNCHER"
assert_contains "$CASE_DIR/run.log" 'stop/remove pulseaudio manually'
run_case $'2\n\n\nn\ny'
assert_not_contains "$CASE_DIR/run.log" 'PipeWire launcher'
new_case global_audio_existing
ln -s "$CASE_DIR/sv/pipewire" "$CASE_DIR/services/pipewire"
run_case $'\n2\n\nn\ny'
assert_absent "$CASE_DIR/home/.config/autostart/pipewire.desktop"
assert_absent "$LAUNCHER"
assert_contains "$CASE_DIR/run.log" 'Existing global audio service pipewire'

# Real dry-run snapshots: no files, links, packages, groups or service actions change.
for greeter in 2 3; do
    new_case "dry_greeter_$greeter"
    snapshot > "$CASE_DIR/before"
    run_case $'1 2\n2\n'"$greeter"$'\nn\ny' direct-dry
    snapshot > "$CASE_DIR/after"
    cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'greeter dry-run modified system'
    [[ ! -s "$CASE_DIR/actions" ]] || fail 'greeter dry-run executed a mutating mock'
    assert_contains "$CASE_DIR/run.log" '^\[dry-run\] xbps-install .*(sddm xorg-minimal|greetd tuigreet)$'
    if [[ "$greeter" == 2 ]]; then
        assert_contains "$CASE_DIR/run.log" '^\[dry-run\] write .*/00-keyboard.conf$'
    fi
done
for greeter in 1 3; do
    new_case "dry_greeter_missing_$greeter"
    rm "$CASE_DIR/bin/noctalia-greeter-session" "$CASE_DIR/system-sessions/niri.desktop"
    cat > "$CASE_DIR/bin/getent" <<'EOS'
#!/usr/bin/env bash
[[ "$2" == tester ]] && echo "tester:x:1000:1000::$VDS_CURRENT_HOME:/bin/bash"
EOS
    repository=''
    [[ "$greeter" != 1 ]] || repository=$'y\n'
    run_case $'1\n\n'"$greeter"$'\n'"$repository"$'n\ny' direct-dry
    assert_contains "$CASE_DIR/run.log" '\[dry-run\] write .*/greetd.toml'
    assert_contains "$CASE_DIR/run.log" '\[dry-run\] write .*/sessions/niri.desktop'
    assert_not_contains "$CASE_DIR/run.log" 'not found; greetd|No greetd session user'
    assert_contains "$CASE_DIR/run.log" 'Log in at (Noctalia Greeter|tuigreet)'
done
for decision in y n; do
    new_case "dry_$decision"
    repository=y
    [[ "$decision" == y ]] || repository=$'n\n' # Then the greeter is asked again.
    GPU_OUTPUT='01:00.0 VGA compatible controller: NVIDIA Corporation AD106 [GeForce RTX 4060 Ti]'
    ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
    snapshot > "$CASE_DIR/before"
    run_case "$(printf '1 2 3\n1 2\n1\n%s\ny\ny\ny\n' "$repository")" direct-dry
    snapshot > "$CASE_DIR/after"
    cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'dry-run modified system'
    [[ ! -s "$CASE_DIR/actions" ]] || fail 'dry-run executed a mutating mock'
    assert_contains "$CASE_DIR/run.log" '\[dry-run\] sv down'
    if [[ "$decision" == y ]]; then
        assert_contains "$CASE_DIR/run.log" '\[dry-run\] write .*/universalrepository.conf'
        assert_contains "$CASE_DIR/run.log" '\[dry-run\] write .*/umbriel/config.toml'
    else
        assert_not_contains "$CASE_DIR/run.log" '\[dry-run\] write .*/universalrepository.conf'
    fi
done

new_case piped_dry_run
snapshot > "$CASE_DIR/before"
run_case $'1\n1\n1\nn\n\ny\ny' pipe-dry
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'piped dry-run modified system'
[[ ! -s "$CASE_DIR/actions" ]] || fail 'piped dry-run executed mutations'
assert_contains "$CASE_DIR/run.log" 'Setup completed successfully'

new_case service_custom
mkdir "$CASE_DIR/services/bluetoothd"
run_case $'2\n\n\nn\ny'
[[ -d "$CASE_DIR/services/bluetoothd" && ! -L "$CASE_DIR/services/bluetoothd" ]] || fail 'overwrote custom service directory'
assert_contains "$CASE_DIR/run.log" 'Preserving existing service entry'
new_case service_down
: > "$CASE_DIR/sv/bluetoothd/down"
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'runit down flag; preserved'
[[ -f "$CASE_DIR/sv/bluetoothd/down" ]] || fail 'removed down flag'
new_case audio_missing_example
rm "$CASE_DIR/examples/wireplumber/10-wireplumber.conf"
run_case $'2\n\n\nn\ny'
assert_absent "$CASE_DIR/home/.config/pipewire/pipewire.conf.d/10-wireplumber.conf"
assert_contains "$CASE_DIR/run.log" 'Missing package example'
assert_not_contains "$CASE_DIR/home/.config/sway/config" 'pipewire'
new_case missing_greeter
MISSING_CMDS=noctalia-greeter-session
run_case $'1\n1\n1\ny\nn\ny'
assert_absent "$CASE_DIR/etc/greetd.toml"
assert_contains "$CASE_DIR/run.log" 'noctalia-greeter-session not found'
assert_absent "$CASE_DIR/services/greetd"
new_case repo_system_existing
printf 'repository=https://universalrepo.pages.dev/void\n' > "$CASE_DIR/system-repos/community.conf"
run_case $'1\n1\n1\nn\ny'
assert_package noctalia
assert_absent "$CASE_DIR/etc/universalrepository.conf"
new_case noop_egl_seat
ln -s "$CASE_DIR/sv/elogind" "$CASE_DIR/services/elogind"
ln -s "$CASE_DIR/sv/seatd" "$CASE_DIR/services/seatd"
run_case $'2\n\n\nn\ny'
assert_no_package seatd
assert_package elogind
assert_contains "$CASE_DIR/run.log" 'Existing seatd preserved'

new_case masked_system_repo
printf 'repository=https://universalrepo.pages.dev/void\n' > "$CASE_DIR/system-repos/community.conf"
printf '# repository disabled\n' > "$CASE_DIR/etc/community.conf"
run_case $'1\n1\n1\nn\n\nn\ny'
assert_no_package noctalia
assert_contains "$CASE_DIR/run.log" 'Add this third-party repository'
assert_absent "$CASE_DIR/etc/universalrepository.conf"
new_case preserve_live_config_link
GPU_OUTPUT='01:00.0 VGA compatible controller: NVIDIA Corporation AD106 [GeForce RTX 4060 Ti]'
printf 'options nvidia-drm modeset=0\n' > "$CASE_DIR/etc/custom-nvidia.conf"
ln -s "$CASE_DIR/etc/custom-nvidia.conf" "$CASE_DIR/etc/nvidia.conf"
run_case $'\n2\n\nn\ny'
assert_link "$CASE_DIR/etc/nvidia.conf" "$CASE_DIR/etc/custom-nvidia.conf"
assert_contains "$CASE_DIR/etc/custom-nvidia.conf" '^options nvidia-drm modeset=0$'
assert_contains "$CASE_DIR/run.log" 'Preserving existing configuration'

new_case installed_elogind_with_seatd
ln -s "$CASE_DIR/sv/seatd" "$CASE_DIR/services/seatd"
echo elogind > "$CASE_DIR/packages"
run_case $'2\n\n\nn\ny'
assert_package turnstile
assert_absent "$CASE_DIR/services/elogind"
assert_contains "$CASE_DIR/run.log" 'elogind installed=true, elogind enabled=false, seatd enabled=true, turnstiled enabled=false'

# Installed packages and enabled services are independent states.
for compositor in 1 2; do
    new_case "installed_elogind_existing_stack_$compositor"
    printf 'elogind\nseatd\nturnstile\n' > "$CASE_DIR/packages"
    ln -s "$CASE_DIR/sv/seatd" "$CASE_DIR/services/seatd"
    ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
    printf 'manage_rundir = yes\nbackend = runit\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf"
    snapshot_session_stack > "$CASE_DIR/session-before"
    run_case "$(printf '%s\n\n\nn\ny\n' "$compositor")"
    assert_absent "$CASE_DIR/services/elogind"
    assert_no_package wireplumber-elogind
    assert_contains "$CASE_DIR/run.log" 'elogind installed=true, elogind enabled=false, seatd enabled=true, turnstiled enabled=true'
    for group in _seatd audio video; do assert_contains "$CASE_DIR/groups" "^$group$"; done
    snapshot_session_stack > "$CASE_DIR/session-after"
    cmp "$CASE_DIR/session-before" "$CASE_DIR/session-after" || fail 'changed existing alternative session stack'
    assert_not_contains "$CASE_DIR/actions" '^sv (down|up)'
    snapshot > "$CASE_DIR/before"
    cp "$CASE_DIR/actions" "$CASE_DIR/actions-before"
    run_case "$(printf '%s\n\n\nn\ny\n' "$compositor")"
    snapshot > "$CASE_DIR/after"
    cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'alternative session repeat changed state'
    cmp "$CASE_DIR/actions-before" "$CASE_DIR/actions" || fail 'alternative session repeat mutated system'
done

new_case elogind_chosen_without_service
run_case $'2\n\n\nn\ny'
ln -s "$CASE_DIR/sv/seatd" "$CASE_DIR/services/seatd"
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'Existing seatd preserved'
assert_no_package turnstile
assert_absent "$CASE_DIR/services/turnstiled"
ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'cannot confirm manage_rundir=no'
assert_no_package turnstile

new_case elogind_service_with_greeter
ln -s "$CASE_DIR/sv/elogind" "$CASE_DIR/services/elogind"
run_case $'2\n\n\nn\ny'
assert_not_contains "$CASE_DIR/run.log" 'elogind messages'
run_case $'2\n\n3\nn\ny'
assert_contains "$CASE_DIR/run.log" "elogind messages.*sudo rm $CASE_DIR/services/elogind"
assert_link "$CASE_DIR/services/elogind" "$CASE_DIR/sv/elogind"
run_case $'2\n\n\nn\ny' # The greeter that is already there counts too.
assert_contains "$CASE_DIR/run.log" "elogind messages.*sudo rm $CASE_DIR/services/elogind"

# Void's installer enables acpid, and elogind handles the same events.
new_case acpid_with_elogind
mkdir "$CASE_DIR/sv/acpid"
echo 'KEYMAP=es' > "$CASE_DIR/etc/rc.conf"
run_case $'9\n2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'is not an option'
save_summary
assert_not_contains "$CASE_DIR/summary" 'Warnings to review|not an option'
ln -s "$CASE_DIR/sv/acpid" "$CASE_DIR/services/acpid"
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" "suspend twice.*sudo rm $CASE_DIR/services/acpid"
assert_link "$CASE_DIR/services/acpid" "$CASE_DIR/sv/acpid"
save_summary
assert_contains "$CASE_DIR/summary" '^Warnings to review:'
assert_contains "$CASE_DIR/summary" '^  → acpid also handles the lid'
assert_not_contains <(sed '1,/Next steps:/d' "$CASE_DIR/summary") 'acpid also'

# The files that the script created already start everything, so a second run has nothing to review.
new_case second_run_without_warnings
echo 'KEYMAP=es' > "$CASE_DIR/etc/rc.conf"
run_case $'1 2 3\n1 2\n1\ny\nn\ny'
cp -a "$CASE_DIR/home" "$CASE_DIR/home-before"
run_case $'1 2 3\n1 2\n\nn\ny'
diff -r "$CASE_DIR/home-before" "$CASE_DIR/home" || fail 'the second run changed the user configuration'
for desktop in Niri Sway Umbriel; do assert_contains "$CASE_DIR/run.log" "Preserving existing $desktop configuration"; done
save_summary
assert_not_contains "$CASE_DIR/summary" 'Warnings to review'

# Without the repository there is no wallpaper to copy, and nothing to do about it.
new_case piped_without_wallpaper
pushd "$CASE_DIR" > /dev/null
run_case $'1\n1\n1\ny\nn\ny' pipe-dry
popd > /dev/null
assert_contains "$CASE_DIR/run.log" 'Local wallpaper not found'
save_summary
assert_not_contains "$CASE_DIR/summary" 'Local wallpaper'

new_case only_elogind
echo elogind > "$CASE_DIR/packages"
ln -s "$CASE_DIR/sv/elogind" "$CASE_DIR/services/elogind"
snapshot_session_stack > "$CASE_DIR/session-before"
run_case $'2\n\n\nn\ny'
assert_package wireplumber-elogind
assert_no_package turnstile
assert_no_package seatd
assert_contains "$CASE_DIR/run.log" 'elogind installed=true, elogind enabled=true, seatd enabled=false, turnstiled enabled=false'
snapshot_session_stack > "$CASE_DIR/session-after"
cmp "$CASE_DIR/session-before" "$CASE_DIR/session-after" || fail 'changed elogind-only stack'

new_case only_seatd_turnstile
printf 'seatd\nturnstile\n' > "$CASE_DIR/packages"
ln -s "$CASE_DIR/sv/seatd" "$CASE_DIR/services/seatd"
ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
printf 'manage_rundir = yes\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf"
snapshot_session_stack > "$CASE_DIR/session-before"
run_case $'2\n\n\nn\ny'
assert_no_package elogind
assert_no_package wireplumber-elogind
assert_contains "$CASE_DIR/run.log" 'elogind installed=false, elogind enabled=false, seatd enabled=true, turnstiled enabled=true'
snapshot_session_stack > "$CASE_DIR/session-after"
cmp "$CASE_DIR/session-before" "$CASE_DIR/session-after" || fail 'changed seatd/turnstile-only stack'

# Both enabled: validate manage_rundir without changing/restarting either service.
for desktop in sway kde; do
    new_case "elogind_turnstile_safe_$desktop"
    answers=$'2\n\n\nn\ny'
    [[ "$desktop" == sway ]] || answers=$'\n2\n\nn\ny'
    printf 'elogind\nturnstile\n' > "$CASE_DIR/packages"
    ln -s "$CASE_DIR/sv/elogind" "$CASE_DIR/services/elogind"
    ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
    printf '# user configuration\n  manage_rundir\t=\tno  \ndebug = yes\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf"
    snapshot_session_stack > "$CASE_DIR/session-before"
    run_case "$answers"
    assert_contains "$CASE_DIR/run.log" 'elogind installed=true, elogind enabled=true, seatd enabled=false, turnstiled enabled=true'
    assert_contains "$CASE_DIR/run.log" 'turnstile manage_rundir=no confirmed'
    assert_not_contains "$CASE_DIR/run.log" 'cannot confirm manage_rundir=no'
    assert_no_package seatd
    snapshot_session_stack > "$CASE_DIR/session-after"
    cmp "$CASE_DIR/session-before" "$CASE_DIR/session-after" || fail 'changed compatible coexistence configuration'
    assert_not_contains "$CASE_DIR/actions" '^sv (down|up)'
    snapshot > "$CASE_DIR/before"
    run_case "$answers"
    snapshot > "$CASE_DIR/after"
    cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'coexistence repeat changed state'
done

for config in missing enabled commented duplicate inline invalid dangling oversized; do
    new_case "elogind_turnstile_uncertain_$config"
    printf 'elogind\nturnstile\n' > "$CASE_DIR/packages"
    ln -s "$CASE_DIR/sv/elogind" "$CASE_DIR/services/elogind"
    ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
    case "$config" in
        missing) ;;
        enabled) printf 'manage_rundir = yes\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf" ;;
        commented) printf '# manage_rundir = no\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf" ;;
        duplicate) printf 'manage_rundir = no\nmanage_rundir = yes\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf" ;;
        inline) printf 'manage_rundir = no # not a valid turnstile boolean\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf" ;;
        invalid) printf 'manage_rundir = NO\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf" ;;
        dangling) ln -s /missing/custom-turnstile.conf "$CASE_DIR/etc/turnstile/turnstiled.conf" ;;
        oversized) printf '%1024smanage_rundir = no\n' '' > "$CASE_DIR/etc/turnstile/turnstiled.conf" ;;
    esac
    snapshot_session_stack > "$CASE_DIR/session-before"
    run_case $'\n2\n\nn\ny'
    assert_package kde-plasma
    assert_no_package seatd
    assert_contains "$CASE_DIR/run.log" 'cannot confirm manage_rundir=no'
    snapshot_session_stack > "$CASE_DIR/session-after"
    cmp "$CASE_DIR/session-before" "$CASE_DIR/session-after" || fail 'changed uncertain coexistence configuration'
    assert_not_contains "$CASE_DIR/actions" '^sv (down|up)'
done

new_case kde_turnstile_safe
echo turnstile > "$CASE_DIR/packages"
ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
printf 'manage_rundir=no\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf"
run_case $'\n2\n\nn\ny'
assert_package elogind
assert_package kde-plasma
assert_absent "$CASE_DIR/services/elogind"
assert_link "$CASE_DIR/services/turnstiled" "$CASE_DIR/sv/turnstiled"
assert_contains "$CASE_DIR/etc/turnstile/turnstiled.conf" '^manage_rundir=no$'
assert_no_package seatd

new_case kde_turnstile_uncertain
printf 'elogind\nturnstile\n' > "$CASE_DIR/packages"
ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
printf 'manage_rundir=yes\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf"
snapshot_session_stack > "$CASE_DIR/session-before"
run_case $'\n2\n\nn\ny' apply 1
assert_no_package kde-plasma
assert_absent "$CASE_DIR/services/elogind"
assert_contains "$CASE_DIR/run.log" 'requires manual reconciliation of manage_rundir'
snapshot_session_stack > "$CASE_DIR/session-after"
cmp "$CASE_DIR/session-before" "$CASE_DIR/session-after" || fail 'KDE modified an uncertain runtime configuration'

new_case coexistence_dry_run
printf 'elogind\nturnstile\n' > "$CASE_DIR/packages"
ln -s "$CASE_DIR/sv/elogind" "$CASE_DIR/services/elogind"
ln -s "$CASE_DIR/sv/turnstiled" "$CASE_DIR/services/turnstiled"
printf 'manage_rundir=yes\n' > "$CASE_DIR/etc/turnstile/turnstiled.conf"
snapshot > "$CASE_DIR/before"
run_case $'\n2\n\nn\ny' direct-dry
snapshot > "$CASE_DIR/after"
cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'coexistence dry-run changed system'
[[ ! -s "$CASE_DIR/actions" ]] || fail 'coexistence dry-run executed mutations'
assert_contains "$CASE_DIR/run.log" 'cannot confirm manage_rundir=no'

new_case unsupported_os
printf 'ID=debian\n' > "$CASE_DIR/os-release"
if check_os; then fail 'accepted a system other than Void Linux'; fi
assert_contains "$CASE_DIR/run.log" 'supports Void Linux only'
check_os --dry-run || fail 'rejected a dry-run on another system'
printf 'ID="void"\n' > "$CASE_DIR/os-release"
check_os || fail 'rejected Void Linux'
SCENARIOS=$((SCENARIOS + 3))

# Every question comes first and nothing changes without the final confirmation.
for answer in n ''; do
    new_case "cancelled_${answer:-enter}"
    ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
    snapshot > "$CASE_DIR/before"
    run_case $'1 2 3\n1 2\n1\ny\ny\ny\n'"$answer" apply 1
    snapshot > "$CASE_DIR/after"
    cmp "$CASE_DIR/before" "$CASE_DIR/after" || fail 'changed the system without confirmation'
    [[ ! -s "$CASE_DIR/actions" ]] || fail 'executed a mutating mock without confirmation'
    assert_contains "$CASE_DIR/run.log" 'Window managers: +Niri, Sway, Umbriel$'
    assert_contains "$CASE_DIR/run.log" 'Environment: +Noctalia, KDE Plasma$'
    assert_contains "$CASE_DIR/run.log" 'Network: +NetworkManager.*dhcpcd'
    assert_contains "$CASE_DIR/run.log" 'Installation cancelled'
done

# The first question chooses the language of everything that follows; run_case checks that they never mix.
new_case language_spanish
LANGUAGE=2
ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
run_case $'1 2 3\n1 2\n1\ns\nsí\ns\ns'
for text in 'Usuario detectado: tester' 'Teclado$' 'Teclado: +Español \(España\)$' 'Gestor de ventanas$' 'Entorno$' 'Greeter \(pantalla de inicio de sesión\)$' '¿Añadir este repositorio de terceros\? \(s/N\)' '¿Quieres NetworkManager\? \(s/N\)' '¿Detenerlos y migrar a NetworkManager\? \(s/N\)' 'Resumen$' 'Gestores de ventanas: +Niri, Sway, Umbriel$' 'Entorno: +Noctalia, KDE Plasma$' 'Repositorio: +añade UniversalRepository$' 'Red: +NetworkManager \(detiene: dhcpcd\)$' '¿Empezar la instalación\? \(s/N\)' 'Instalación completada' 'Inicia sesión en Noctalia Greeter y elige la sesión'; do
    assert_contains "$CASE_DIR/after-language" "$text"
done
for pkg in niri sway umbriel noctalia kde-plasma noctalia-greeter NetworkManager; do assert_package "$pkg"; done

# Enter chooses the system's language.
for locale in LANG=es_MX.UTF-8:2 LANG=en_GB.UTF-8:1 LANG=C:1 LC_ALL=es_AR.UTF-8:2 LC_MESSAGES=es_ES.UTF-8:2; do
    new_case "language_default_${locale//[^A-Za-z]/_}"
    LANGUAGE=''
    LOCALE=(LC_ALL= LC_MESSAGES= LANG=C "${locale%:*}")
    run_case $'2\n\n\nn\ny'
    if [[ "${locale#*:}" == 2 ]]; then
        assert_contains "$CASE_DIR/run.log" 'Enter = Español$'
        assert_contains "$CASE_DIR/after-language" 'Gestores de ventanas: +Sway$'
        assert_not_contains "$CASE_DIR/after-language" "$ENGLISH"
    else
        assert_contains "$CASE_DIR/run.log" 'Enter = English$'
        assert_contains "$CASE_DIR/after-language" 'Window managers: +Sway$'
        assert_not_contains "$CASE_DIR/after-language" "$SPANISH"
    fi
done

new_case language_asked_again
LANGUAGE=$'3\n1 2\n2'
run_case $'2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" '"3" is not an option, try again'
assert_contains "$CASE_DIR/run.log" '"3" no es una opción, prueba otra vez'
assert_contains "$CASE_DIR/run.log" 'Elige solo uno'
assert_contains "$CASE_DIR/run.log" 'Gestores de ventanas: +Sway$'

# Before the language is known, errors come in both.
new_case errors_before_language
printf 'ID=debian\n' > "$CASE_DIR/os-release"
if check_os; then fail 'accepted a system other than Void Linux'; fi
assert_contains "$CASE_DIR/run.log" 'supports Void Linux only'
assert_contains "$CASE_DIR/run.log" 'solo soporta Void Linux'
SCENARIOS=$((SCENARIOS + 1))

# The user only sees one language, so a message without the other would go unnoticed.
new_case messages_in_both_languages
string='"([^"\\]|\\.)*"'
sed -E ':join; /\\$/ { N; s/\\\n[[:space:]]*//; b join }' "$TARGET_SCRIPT" |
    grep -v 'text "$@"' | # The helpers themselves.
    sed -E "s/\\\$(\{[^}]*\}|[A-Za-z_]+)//g" | # Variable names are in English.
    grep -oE "(^|[^a-z_])(log_(step|info|ok|warn|error)|say|ask_yes_no|text) [\"'\$].*" > "$CASE_DIR/messages"
[[ "$(wc -l < "$CASE_DIR/messages")" -gt 100 ]] || fail 'could not list the messages'
if grep -vE "^.?[a-z_]+ $string $string" "$CASE_DIR/messages" >&2; then fail 'messages in only one language'; fi
sed -E "s/^.?[a-z_]+ ($string) .*/\1/" "$CASE_DIR/messages" > "$CASE_DIR/english"
sed -E "s/^.?[a-z_]+ $string ($string).*/\2/" "$CASE_DIR/messages" > "$CASE_DIR/spanish"
assert_not_contains "$CASE_DIR/english" "$SPANISH"
assert_not_contains "$CASE_DIR/spanish" "$ENGLISH"
SCENARIOS=$((SCENARIOS + 1))

# Everything the user answers fits in 80 columns; the names of the GPUs may not.
for language in 1 2; do
    new_case "menus_fit_$language"
    LANGUAGE="$language"
    run_case $'1 2 3\n1 2\n1\ny\ny\nn' apply 1
    sed 's/\x1b\[[0-9;]*m//g' "$CASE_DIR/run.log" | sed -n '/Idioma/,/^  \(Environment\|Entorno\): /p' | grep '^  ' | grep -vE '^  (GPU: |  → )' > "$CASE_DIR/menus"
    assert_contains "$CASE_DIR/menus" 'tuigreet'
    assert_not_contains "$CASE_DIR/menus" '^.{81}'
done

# KDE Plasma is not in the first list, so that question must say where it is before the answer.
new_case kde_explained_with_window_managers
run_case $'\n2\n\nn\ny'
sed -n '/^Window manager$/,/^  >/p' "$CASE_DIR/after-language" > "$CASE_DIR/question"
assert_contains "$CASE_DIR/question" 'KDE Plasma has its own window manager.*next question'
assert_contains "$CASE_DIR/question" 'If you only want KDE, press Enter'
assert_package kde-plasma
assert_absent "$CASE_DIR/services/sddm" # kde-plasma installs it, but nobody chose it.
assert_contains "$CASE_DIR/run.log" '^ +dbus-run-session startplasma-wayland$'

new_case invalid_answers_asked_again
run_case $'1 9\nniri\n1\n3\n\n\nmaybe\nno\nx\nsí'
for answer in 9 niri 3; do assert_contains "$CASE_DIR/run.log" "\"$answer\" is not an option"; done
for answer in maybe x; do assert_contains "$CASE_DIR/run.log" "\"$answer\": answer y or n"; done
assert_package niri
for pkg in sway umbriel noctalia kde-plasma NetworkManager; do assert_no_package "$pkg"; done

new_case nothing_selected_asked_again
run_case $'\n\n2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" 'Nothing selected'
assert_package sway

new_case noctalia_without_window_manager
run_case $'\n1 2\n1\n1 2\n1\ny\nn\ny'
assert_contains "$CASE_DIR/run.log" 'Noctalia needs a window manager'
for pkg in niri noctalia kde-plasma; do assert_package "$pkg"; done

new_case gpu_choice_asked_again
GPU_OUTPUT=$'00:02.0 VGA compatible controller [0300]: Intel Corporation UHD Graphics 620 [8086:5917] (rev 07)\n01:00.0 3D controller [0302]: NVIDIA Corporation GP107M [GeForce GTX 1050 Mobile] [10de:1c8d] (rev a1)'
run_case $'\n4\n3\n2\n\n\nn\ny'
assert_contains "$CASE_DIR/run.log" '"4" is not an option'
assert_contains "$CASE_DIR/run.log" 'GPU: +Intel Corporation UHD Graphics 620 \+ NVIDIA Corporation GP107M \[GeForce GTX 1050 Mobile\]$'
assert_package mesa-vulkan-intel
assert_package nvidia580

# EOF/invalid choices terminate promptly under timeout, never wait forever.
new_case input_eof
run_case '' apply 1
new_case invalid_desktop
run_case $'9' apply 1
assert_contains "$CASE_DIR/run.log" '"9" is not an option'
new_case repo_eof
run_case $'1\n1\n1' apply 1
assert_absent "$CASE_DIR/etc/universalrepository.conf"
new_case migration_eof
ln -s "$CASE_DIR/sv/dhcpcd" "$CASE_DIR/services/dhcpcd"
run_case $'2\n\n\ny' apply 1
assert_link "$CASE_DIR/services/dhcpcd" "$CASE_DIR/sv/dhcpcd"

echo "All $SCENARIOS mock smoke scenarios passed (apply, repeat and dry-run)."
