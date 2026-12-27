# Full guide

[Español](guia.md) | [Back to the README](../README.md)

Minimal, interactive post-installation script for Void Linux. Choose the window manager (Niri, Sway, Umbriel), the environment (Noctalia, KDE Plasma) and the greeter (Noctalia Greeter, SDDM, tuigreet) separately: Niri + Noctalia, Umbriel + Noctalia, several at once, or a window manager on its own. It asks in English or Spanish and sets the keyboard you choose. The script retains `set -euo pipefail` and supports `--dry-run`.

## Requirements and installation

- Void Linux, internet access, root execution and a non-root desktop user.
- An interactive terminal (`/dev/tty`), including for dry runs and confirmations.
- Current XBPS on older installation images (`sudo xbps-install -Su xbps` if XBPS requests an update), then a full system update with `sudo xbps-install -Su` before installing the desktop.
- Review the script before running it. Configuration and network migrations may need manual reconciliation.
- `git` or `curl`, depending on how you install. A new Void system has neither, so the first command below adds it.

```bash
sudo xbps-install -S git
git clone https://github.com/SirOtter0/void-desktop-setup.git
cd void-desktop-setup
sudo ./void-desktop-setup.sh
```

Quick installation remains available:

```bash
sudo xbps-install -S curl
curl -sL https://raw.githubusercontent.com/SirOtter0/void-desktop-setup/main/void-desktop-setup.sh | sudo bash
```

The script reads prompts from `/dev/tty`, including when its source is piped into Bash. The desktop user is normally determined from `SUDO_USER` or the login session.

For the bundled wallpaper, use the Git clone installation so `void-desktop-setup-default.jpg` is beside the script. The piped command downloads only the script; without a local or previously installed image, wallpaper setup is skipped.

## Questions and summary

Every question comes first. After the language and the keyboard, the window manager, the environment and the greeter are separate choices:

| Question | Options |
| --- | --- |
| Language (only one number) | `1` English, `2` Spanish. Everything the script shows after it is in that language; XBPS writes in English. The system's own language does not change |
| [Keyboard](#keyboard) (only one number) | `1` Spanish (Spain), `2` Spanish (Latin America), `3` English (US), `4` English (UK), `5` French, `6` German, `7` Italian, `8` Portuguese (Portugal), `9` Portuguese (Brazil) |
| Window manager (one or more numbers) | `1` Niri, `2` Sway, `3` Umbriel |
| Environment (one or more numbers) | `1` Noctalia: bar, launcher and panels for the chosen window managers<br>`2` KDE Plasma: full desktop with its own window manager, as a separate session |
| [Greeter](#greeter), the login screen (only one number) | `1` Noctalia Greeter, `2` SDDM, `3` tuigreet |

In the first two, Enter takes the option shown on screen: the system's language, and the keyboard the console already uses.

For example, answering `1 3`, `1` and `1` to the other three installs Niri + Noctalia and Umbriel + Noctalia with Noctalia Greeter, where you choose one when logging in. In these three, press Enter to leave the question empty: no window manager for KDE Plasma alone, no environment for a window manager on its own, or no greeter to log in on the console. To install every desktop, answer `1 2 3` and `1 2`. Noctalia needs at least one window manager.

An invalid answer is asked again. The script then shows what it is going to do and waits:

```text
Summary
  GPU:                   Intel Corporation UHD Graphics 620
  Window managers:       Niri, Umbriel
  Environment:           Noctalia
  Greeter:               Noctalia Greeter
  Keyboard:              English (US)
  Repository:            adds UniversalRepository
  Network:               unchanged

  Start the installation? (y/N):
```

In yes/no questions Enter means no, and `y` or `s` (also `yes`, `si`, `sí`) means yes. Cancelling installs nothing and exits with status 1. The only package that can be installed before this point is `pciutils`, when `lspci` is missing, because it is needed to detect the GPU. After you confirm, the only question left is whether to trust the key of the added repository; XBPS asks it before any download.

When it finishes, the script lists every warning again, with the lines or commands to copy, because a text console cannot scroll back to them.

## Keyboard

One answer sets the keyboard everywhere you type:

| Where | What the script writes |
| --- | --- |
| Login screen: Noctalia Greeter or SDDM, or LightDM, LXDM, SLiM or XDM if already enabled | `/etc/X11/xorg.conf.d/00-keyboard.conf`, which any Xorg session reads too |
| Console and tuigreet | `KEYMAP` in `/etc/rc.conf`, which applies at the next boot |
| Niri, Sway and Umbriel | The layout in the new configuration |
| KDE Plasma | A new `~/.config/kxkbrc` |

Enter takes the keyboard the console already uses. If none is set, or it is the US one, the script's language decides: Spanish (Spain) or English (US).

What you already had is kept: existing desktop configurations, a layout set in other Xorg files, and a console keymap that is not one of these keyboards. The script says what it keeps and, except for Xorg, which line sets the keyboard you chose. If your keyboard is not in the list, choose the closest one and then change the layout in those files and, in Niri, the [shortcuts](#niri-shortcuts) with symbols. To change it later, run the script again: it updates the login screen and the console.

A `[keyboard]` layout in Noctalia Greeter's `greeter.toml` takes precedence over the Xorg file. SDDM shows `us` until you press a key, even though it already uses the keyboard you chose.

With another keyboard, the symbols in your password may be on other keys. That includes the passphrase of an encrypted disk if you use mkinitcpio with its `keymap` hook, which reads `KEYMAP` from `/etc/rc.conf` when it generates the initramfs. dracut, Void's default, does not read that file.

## Niri shortcuts

New Niri configurations have the shortcuts of [Niri's default one](https://niri-wm.github.io/niri/Getting-Started.html#main-default-hotkeys), written for the keyboard you choose. The ones whose program the script does not install, such as the screen locker, are left out. `Mod` is the Super (Windows) key. These are the main ones:

| Shortcut | What it does |
| --- | --- |
| `Mod+?` | Shows the list of main shortcuts |
| `Mod+Return` | Opens the terminal (Kitty) |
| `Mod+D` or `Mod+Shift+E` | Opens the launcher (Fuzzel) |
| `Mod+Q` | Closes the window |
| `Mod` + arrows | Goes to another window; with `Ctrl` as well, moves the window |
| `Mod+1` to `Mod+9`, `Mod+Page Up`, `Mod+Page Down` | Goes to another workspace; with `Ctrl` as well, takes the window there |
| `Mod+O` | Shows all windows and workspaces |
| `Mod+[`, `Mod+]` | Puts the window in the column on that side, or takes it out of the one it shares |
| `Mod+-`, `Mod++`, `Mod+R` | Changes the width |
| `Mod+F`, `Mod+Shift+F` | Full width, full screen |
| `Mod+V` | Makes the window float, or puts it back |
| `Print` | Takes a screenshot |
| `Ctrl+Alt+Delete` | Leaves Niri, after confirming with Enter |

Type the symbols as usual on your keyboard: on a Spanish one, `Mod+[` is `Mod`, `AltGr` and the key to the right of P. Niri's list calls AltGr `Mod5`. On a French keyboard, the numbers do not need Shift, and `Mod+)` replaces `Mod+-`, which shares its key with the 6.

In Niri's default configuration, `Mod+Shift+E` also leaves Niri. Here it opens the launcher, as in the Umbriel configuration.

With Noctalia, the volume, microphone, media and brightness keys go through it. Without it, the volume and microphone keys use `wpctl`, and the media and brightness keys do nothing.

An existing configuration is kept. If it has no shortcuts to move between windows, like the ones written by earlier versions, the script shows a command that renames it: run that command and then the script again.

## Greeter

The greeter is the login screen. Only one can run, so this question takes a single number. It does not depend on the desktops you choose: each greeter lists every installed Wayland session.

| Option | Description | Packages |
| --- | --- | --- |
| `1` Noctalia Greeter | Graphical, by the Noctalia project; it also works without Noctalia | `greetd noctalia-greeter` |
| `2` SDDM | Graphical, KDE's usual one. Its login screen runs on Xorg, which is installed with it | `sddm xorg-minimal` |
| `3` tuigreet | Text mode, the lightest. `F3` changes the session and `F12` opens the power menu | `greetd tuigreet` |
| Enter | None: you log in on the console and [start the session there](#seats-sessions-and-portals) | |

If a login manager is already enabled, Enter keeps it. The script does not add a second one, and it never disables the active one, because that would end the session it started. To change it, remove its service from a text console, for example with `sudo rm /var/service/sddm`, and run the script again. Noctalia Greeter and tuigreet both run on greetd, so to change between them just run the script again. `kde-plasma` also brings the `sddm` package, which stays disabled unless you choose SDDM.

For the stock Niri and Sway sessions, the script creates `/usr/local/share/wayland-sessions/niri.desktop` and `sway.desktop`, which launch the compositor through `dbus-run-session` and so provide a user D-Bus bus. It does so without a greeter too, in case you add one later. The packaged Umbriel (`start-umbriel`) and Plasma sessions already start their own bus, and tuigreet starts one for every session. Existing local entries and customized launch commands are preserved.

Every greeter uses the [keyboard](#keyboard) you choose.

## Package sources and Noctalia consent

Niri, Sway, KDE (`kde-plasma`), SDDM and tuigreet use official Void packages. Noctalia, Noctalia Greeter and [Umbriel](https://github.com/noctalia-dev/umbriel), Noctalia's own Wayland compositor, use `https://universalrepo.pages.dev/void`, a **third-party repository not maintained by Void Linux**. It currently provides x86_64 glibc packages only.

Every selection installs `dejavu-fonts-ttf`, because a minimal system may have no font for the terminal, the launcher or Noctalia.

Choosing Noctalia, Noctalia Greeter or Umbriel asks explicitly before adding that repository. Declining it skips all three and keeps the rest of the selection. If you had chosen Noctalia Greeter, the script then asks for another greeter; if no desktop is left, it asks for the desktops again.

The repository is prepared right after the confirmation. `xbps-install -S` reads key approval from the interactive terminal without `-y`, and the packages are looked up in the synchronized metadata, because XBPS also reports success when a repository is unreachable. If the key is declined or none of the packages you chose is available, the script removes the repository file it has just added (a declined key would block every later install) and continues with the rest, without a greeter if you had chosen Noctalia Greeter; if Umbriel was the only desktop, it stops because nothing is left to install. A repository that was already configured is never modified: if XBPS cannot use it, the script explains the problem and stops before installing anything. The same prompt is simulated in `--dry-run` without writing a repository file.

An existing active `repository=` entry for `https://universalrepo.pages.dev/void`, or for the project's SourceForge address `https://sourceforge.net/projects/universalrepository/files/void` (with an optional trailing slash), is reused from `/etc/xbps.d/*.conf` or `/usr/share/xbps.d/*.conf`; no duplicate or new consent prompt is added. System files masked by an `/etc/xbps.d` file of the same name are ignored, as in XBPS. A different existing file at `/etc/xbps.d/10-universalrepository.conf` is preserved, and Noctalia, Noctalia Greeter and Umbriel are skipped with a warning. XBPS remains responsible for repository signature checks and key import prompts; it asks even with `-y`, so the script always connects it to the interactive terminal, also when piped into Bash.

This URL follows the [current Noctalia installation documentation](https://docs.noctalia.dev/noctalia/getting-started/installation/#void). If an active `repo.voiders.dev` entry is found, the script skips Noctalia, Noctalia Greeter and Umbriel with a migration warning, even when the new repository is also present. It does not delete or rewrite repository configuration. Back up and migrate the old entry manually before rerunning; changing repositories does not require updating installed packages.

## GPU drivers and Vulkan

The script reads VGA, 3D and Display controllers from `lspci -nn` by PCI class, so a sound card or SSD with "3D" in its name is not taken for a GPU. With several GPUs, select the dedicated GPU, the integrated GPU (Intel or AMD), or both. Both installs the detected vendors' driver packages.

| GPU | Packages / selection |
| --- | --- |
| AMD | `mesa-dri vulkan-loader mesa-vulkan-radeon mesa-vaapi linux-firmware-amd` |
| Intel | `mesa-dri vulkan-loader mesa-vulkan-intel intel-video-accel linux-firmware-intel libvdpau-va-gl`, plus VA-API driver selection |
| NVIDIA Turing and newer | `nvidia`, including GeForce RTX 4060 Ti (Ada) |
| NVIDIA Maxwell, Pascal, Volta | `nvidia580`, including GP107M / GTX 1050 Mobile (Pascal) |
| NVIDIA Kepler | `nvidia470` |
| NVIDIA Fermi | `nvidia390` |
| NVIDIA Tesla and older, undetermined generation, incompatible mixed generations | Mesa/Nouveau fallback: `mesa-dri vulkan-loader` |
| Unknown/no GPU | `mesa-dri vulkan-loader` |

NVIDIA selection uses known chip codenames (TU/GA/AD/GH/GB, GM/GP/GV, GK, GF) and unambiguous modern GeForce RTX 20–50 / GTX 16 model names. Marketing names with ambiguous generations, such as GT 730 without a codename, do not select a legacy driver. Unrecognized future codenames also fall back safely.

Recognized NVIDIA branches use `void-repo-nonfree`, the corresponding `<driver>-opencl` package and `vulkan-loader`. `nvidia-settings` is bundled in the driver package, not installed as a separate package. Outside dry runs, the branch must exist in synchronized XBPS metadata; otherwise the script falls back to Mesa/Nouveau. A different already installed NVIDIA branch is preserved and requires manual migration.

For supported DRM branches, a new `/etc/modprobe.d/nvidia-modeset.conf` contains `options nvidia-drm modeset=1`. Existing configurations remain untouched. No DRM option is added for `nvidia390`; no kernel command line is edited. **`nvidia470` and `nvidia390` lack the GBM support needed by Niri/Sway/Umbriel**: use Nouveau or a compatible X11 session for that hardware.

Intel uses `libva-intel-driver` (`i965`) for the PCI IDs that `iHD` does not support (GPUs older than Broadwell, and Cherry Trail, from the Linux kernel's ID table) and for the names matched by the existing HD/GMA/generation heuristic. Any other Intel GPU uses `intel-media-driver` (`iHD`). A new `/etc/profile.d/intel-gpu.sh` selects VA-API and `VDPAU_DRIVER=va_gl`. An existing profile is preserved.

## PipeWire and Bluetooth

Installs `pipewire wireplumber alsa-pipewire bluez libspa-bluetooth`. `libspa-bluetooth` is the current Void package for PipeWire Bluetooth audio. Enables the real `bluetoothd` service and adds the desktop user to `bluetooth`; pairing and selecting headset profiles remain user actions.

PipeWire, WirePlumber and pipewire-pulse run **in the user session**, never as new global runit services. Following the Void Handbook, creates absent links:

- `~/.config/pipewire/pipewire.conf.d/10-wireplumber.conf` → `/usr/share/examples/wireplumber/10-wireplumber.conf`.
- `~/.config/pipewire/pipewire.conf.d/20-pipewire-pulse.conf` → `/usr/share/examples/pipewire/20-pipewire-pulse.conf`.
- `/etc/alsa/conf.d/50-pipewire.conf` and `99-pipewire-default.conf` → corresponding files in `/usr/share/alsa/alsa.conf.d/`.

PipeWire then launches WirePlumber and its PulseAudio interface in the documented order. Applications using PulseAudio or ALSA have their respective interfaces prepared.

Every desktop starts PipeWire through `/usr/local/bin/void-desktop-pipewire`, which the script writes. When you close a session that you started on the console, its PipeWire keeps running. It has lost the D-Bus bus of that session, and with it the sound devices, but it does not let the next session start its own, which would leave that session without sound. The launcher stops that PipeWire first; it does not touch one whose session is still open.

Plasma starts the launcher from a new `~/.config/autostart/pipewire.desktop`. New Niri configurations use `spawn-at-startup`; new Sway configurations include `/etc/sway/config`, bind `Mod+Return` and `Mod+d` to the installed Kitty and Fuzzel (the default config expects foot and wmenu), start the launcher and import the Wayland environment into the D-Bus activation environment; with Noctalia, they also start it and hide the bar of the default config. New Umbriel configurations include the packaged `/usr/share/umbriel/config.toml` and start the launcher, and Noctalia when selected, through `autostart`. Existing compositor configurations are preserved. When one lacks the launcher, the D-Bus import in Sway, or Noctalia if you add it later, the script prints the lines it needs.

If `pulseaudio` is installed or a global audio service already exists, the script warns and skips adding automatic audio startup. Stop/remove PulseAudio and migrate global audio services manually before using PipeWire. Custom PipeWire configurations and conflicting links are preserved; reconcile their startup overrides manually. Missing required package examples also suppress automatic startup.

## Seats, sessions and portals

The default is `elogind` with `dbus` and `wireplumber-elogind`, providing seat access, login sessions and `XDG_RUNTIME_DIR` for Niri, Sway, Umbriel and Plasma. No additional seatd service or broad device-access groups are needed for this default.

elogind runs without its own service: Void's PAM files and login managers start it through D-Bus. With the service enabled as well, it would find elogind already running, fail and restart forever, filling the consoles with messages. Earlier versions of this script enabled it; the script keeps an enabled service and tells you how to remove it if that happens. It also tells you when `acpid` is enabled, as Void's installer can leave it: both react to the lid and the power button, so a laptop may suspend twice.

The script distinguishes an installed elogind package from enabled `elogind`, `seatd` and `turnstiled` services, and reports each state independently. Enabled means a runit entry exists; this does not prove that the daemon is running or managing the current session. Elogind is normally started through D-Bus, so inspect the live session separately when necessary.

For Niri/Sway/Umbriel, an existing enabled seatd/turnstile stack is retained unless elogind is already in use: its service is enabled, or `wireplumber-elogind`, which this script installs with it, is present. **The elogind package alone does not count.** Missing components are installed and enabled, and the user receives `_seatd`, `audio` and `video` membership. Seatd handles seats; turnstile supplies runtime directories and session management. If elogind is in use and seatd is enabled, both are preserved and `_seatd` membership is prepared; no extra turnstile service is added.

The current Void Handbook permits turnstile with or without elogind. When turnstile is enabled and elogind is in use, the script checks `/etc/turnstile/turnstiled.conf` for an unambiguous `manage_rundir = no`, leaving runtime-directory management to elogind. It never edits that file or removes/restarts existing session services. Missing/unreadable configuration, duplicate assignments, invalid values or oversized lines produce a clear warning; an already enabled combination is preserved without aborting. The check requires one explicit `no` assignment (case-sensitive, allowing surrounding whitespace); a commented-out setting or `no # comment` is not confirmation. Inspect whether the running daemon has loaded the configuration before logging in again. This coexistence is supported currently and may change in future Void releases.

KDE uses elogind. An existing seatd service is preserved because seat management is separate. If turnstile is enabled and elogind is not in use yet, the script requires the same confirmed `manage_rundir = no` before introducing elogind; otherwise it warns and stops before installing KDE or changing session services, for manual reconciliation. An installed elogind package alone never triggers that stop. If elogind is already in use, KDE installation continues while reporting any uncertain/conflicting runtime configuration for manual correction. SDDM's service also starts an installed elogind, so choosing SDDM with turnstile enabled shows the same warning.

A graphical session needs a **user D-Bus bus** as well as `XDG_RUNTIME_DIR`. For a TTY session with elogind, use:

```bash
dbus-run-session niri --session
dbus-run-session sway
start-umbriel  # starts its own user bus
dbus-run-session startplasma-wayland
```

From a [greeter](#greeter), the session entries already take care of that bus.

| Selected desktop | Portal backends and configuration |
| --- | --- |
| KDE Plasma | `xdg-desktop-portal-kde` + GTK fallback; packaged KDE selection |
| Sway | `xdg-desktop-portal-wlr` + GTK; `sway-portals.conf` routes screenshots/screencasts to wlroots and other interfaces to GTK |
| Niri | `xdg-desktop-portal-gnome` + GTK; `niri-portals.conf` routes access, notifications and file selection to GTK, avoiding a Nautilus requirement; also installs `gnome-keyring` for the Secret portal |
| Umbriel | `xdg-desktop-portal-umbriel` + GTK; the package's own `umbriel-portals.conf` is used and no user file is written |

All selections include `xdg-desktop-portal` and `xdg-desktop-portal-gtk`. Backends are installed only for the selected desktops; selecting all installs all of them with desktop-specific routing. Existing portal configuration is never overwritten. Niri's portal support requires starting it as a session (`--session`); Sway's generated configuration imports `WAYLAND_DISPLAY` and `XDG_CURRENT_DESKTOP=sway`. Keyring unlocking/PAM integration is not configured automatically.

## NetworkManager and services

NetworkManager remains optional. Installs `NetworkManager network-manager-applet`, adds the user to `network`, and enables system D-Bus before NetworkManager.

Before enabling it, scans enabled runit entries for `dhcpcd`, `wpa_supplicant` (including interface-specific entries), `dhclient`, `udhcpc`, `iwd`, ConnMan and wicd. When conflicts exist, a separate explicit confirmation is required to stop/disable them, and the summary lists them. The warning explains that connectivity, including SSH, can drop and that new connection settings may be needed.

Downloads finish before migration. Only service symlinks are removed, after `sv down` succeeds; package/configuration files remain. Declining preserves existing networking and skips NetworkManager. Custom service directories or a missing/custom NetworkManager/D-Bus entry require manual migration. A stop failure keeps the original service links, attempts to restart any services already stopped, and aborts before enabling NetworkManager. A failure to create the NetworkManager service link attempts to restore the previous links and restart their services. A NetworkManager/D-Bus runit `down` flag also leaves the existing network in place. Repeat runs do not repeat the migration; dry runs only describe it.

Conflict detection covers enabled entries in `/var/service`, not independently launched daemons, custom service names or scripts in `rc.local`. Check those manually. NetworkManager's D-Bus-managed supplicant is distinct from a separately enabled `wpa_supplicant` runit service. No existing connection settings are converted automatically.

Other global services enabled when present are `dbus`, `bluetoothd`, `seatd` and `turnstiled` if you already use them instead of elogind, and the service of the greeter you choose (`greetd` or `sddm`) once it is configured. The greeter waits for the next boot, so that it does not cover the terminal before the final summary. Missing services, custom service entries and existing runit `down` flags are reported and preserved.

## Configuration preservation and dry run

Existing files, custom symlinks (including dangling links), wallpapers and service entries are preserved. The keyboard question changes only two files that may already exist: `/etc/rc.conf`, where it sets `KEYMAP`, and `00-keyboard.conf`, if the script wrote it. In Plasma, the link that earlier versions created to start [PipeWire](#pipewire-and-bluetooth) is replaced by a file that uses the launcher. Identical files and expected symlinks are reused. New user configuration directories/files belong to the desktop user; existing trees are not recursively chowned. Installed packages are skipped. One backed-up migration is greetd's recognized, unmodified `agreety --cmd /bin/sh` default: when you choose Noctalia Greeter or tuigreet, it is backed up once as `config.toml.void-desktop-setup.bak` and its session is changed to that greeter. If a later run chooses the other one, only the command this script wrote is replaced. A configuration that already starts the chosen greeter is kept, along with your own options. The packaged virtual terminal (`vt = 7`) is kept, because Void's agetty services own tty1–tty6; the script warns when greetd shares a terminal with an enabled agetty, as with the `vt = 1` written by earlier versions. Any other custom greetd file, or an existing backup, prevents automatic migration, with a warning and no new greetd service activation.

New Niri, Sway and Umbriel configurations use the [keyboard](#keyboard) you choose. Niri's is minimal, with its [usual shortcuts](#niri-shortcuts). Umbriel's adds `Mod+Shift+E` for Fuzzel to the packaged shortcuts, such as `Mod+Return` (Kitty), `Mod` alone (Noctalia launcher), `Mod+Q` (close window) and `Mod+Escape` (quit, after confirming with Enter). Without Noctalia, `Mod` alone opens Fuzzel and the volume keys use `wpctl`; the packaged media and brightness keys need Noctalia. In Niri, Noctalia starts with `noctalia --daemon` when its binary is available. Noctalia Greeter uses the installed `noctalia-greeter-session` wrapper, and both greetd greeters use an existing `_greeter` or `greeter` account. Noctalia Greeter's state directory and new `greeter.toml` are created with that account's ownership. Existing custom greeter settings remain untouched.

For a fresh Noctalia profile, the bundled JPEG is installed in `/usr/share/backgrounds/` and selected through `~/.config/noctalia/00-void-desktop-setup.toml`. Existing TOML, legacy `settings.json`, or GUI-managed `~/.local/state/noctalia/settings.toml` prevent profile seeding and are preserved. Noctalia Greeter receives the same image, with or without Noctalia, with `fill_mode = "crop"` and a complete Synced palette, required by Greeter 1.2.1. A comment-only packaged greeter file or the script's old minimal wallpaper settings can be upgraded once, with a `greeter.toml.void-desktop-setup.bak` backup; other settings and symlinks are preserved.

```bash
sudo ./void-desktop-setup.sh --dry-run
```

Dry runs still ask every question, including the final confirmation, read package/service state and report planned actions, but execute no modifying commands or file writes. When a package has not been installed, some service/example availability checks can only be resolved by a real installation.

## Tests and remaining validation

```bash
bash -n void-desktop-setup.sh tests/mock-smoke-tests.sh
bash tests/mock-smoke-tests.sh
shellcheck void-desktop-setup.sh tests/mock-smoke-tests.sh  # when installed
```

The mock harness runs package, group and service commands as mocks, and real file operations only in temporary directories. Apply runs source the actual script and replace platform preflight checks; direct and stdin-fed dry runs exercise its normal entrypoint, including the executable bit and piped installation path. Scenarios cover Intel/AMD, multiple NVIDIA generations, unknown/mixed GPUs, window manager, environment and greeter combinations, both languages, every keyboard and its Niri shortcuts, invalid answers and cancellation, audio/Bluetooth/Vulkan, session alternatives, network consent/conflicts/failure, Noctalia consent/reuse, repository failures, custom files/links, repeated execution and dry-run snapshots. Input paths have timeouts so missing input cannot hang the suite.

The Niri + Noctalia path was installed in a Void live QEMU VM on 2026-10-04. On 2026-10-10, graphical greeter login, a Niri session with a user D-Bus bus, Noctalia, Kitty, and the bundled wallpaper in both the greeter and desktop were verified with KVM and VirtIO OpenGL. Generated configuration passed `niri validate` and `noctalia config validate`.

On 2026-12-25 and 2026-12-26 the script was run on Void installed to disk (x86_64 glibc), in QEMU VMs with software rendering. Each of these combinations was installed, restarted and used from its login screen:

| Window manager and environment | Greeter | Also |
| --- | --- | --- |
| Niri, Sway and Umbriel + Noctalia | Noctalia Greeter | |
| Sway | tuigreet | Latin American keyboard, messages in English |
| KDE Plasma | SDDM | NetworkManager instead of dhcpcd |
| Niri, Sway and Umbriel + Noctalia, and KDE Plasma | SDDM | NetworkManager instead of dhcpcd; installed with the previous version, then updated |

Every session had a user D-Bus bus, the sound card in `wpctl status`, portals that answered and the chosen keyboard. Each greeter listed every session once, accepted a password that needs that keyboard and came back after closing the session. The console keyboard and NetworkManager were still in place after a reboot, and a second run changed no files. The four desktops also started one after another from the console, without a greeter.

In the first VM, a virtual keyboard pressed every [Niri shortcut](#niri-shortcuts) on each of the nine keyboards, and Niri 26.04 ran the right action every time. On the Spanish one, the effect of the shortcuts in that table and of the volume and microphone keys was checked too, with and without Noctalia for those keys.

Checked outside Void, with the files the script generates: Umbriel without Noctalia in a QEMU VM, where the launcher and volume keys called Fuzzel and `wpctl`; the repository setup (key accepted or declined, unreachable repository, cancelled) with real XBPS and local signed test repositories; and the nine keyboards in libxkbcommon 1.13.2 and kbd 2.9.0, the versions Void packages.

Remaining checks include:

- Real GPUs: the Intel, AMD and NVIDIA drivers, NVIDIA DKMS against the actual kernel/headers, DRM/KMS and RTX 4060 Ti login. NVIDIA's nonfree packages are architecture/libc limited.
- XBPS availability for other architectures and for musl.
- Audible playback, ALSA applications, and Bluetooth pairing and headset playback/microphone/profile switching.
- Wi-Fi with NetworkManager: credentials and reconnection.
- The media and brightness keys: the VMs had no player and no display with adjustable brightness.
- Screen sharing and file dialogs from real applications, and the lid and suspend on a laptop.

Nouveau fallback does not remove existing NVIDIA packages/blacklists or guarantee Vulkan support. Legacy drivers may fail with current kernels and do not imply compatibility with every selected Wayland compositor. Preserved custom configuration can require manual integration even when the script completes.

## Documentation consulted

- Void Handbook: [NVIDIA](https://docs.voidlinux.org/config/graphical-session/graphics-drivers/nvidia.html), [AMD](https://docs.voidlinux.org/config/graphical-session/graphics-drivers/amd.html), [Intel](https://docs.voidlinux.org/config/graphical-session/graphics-drivers/intel.html).
- Void Handbook: [PipeWire](https://docs.voidlinux.org/config/media/pipewire.html), [Bluetooth](https://docs.voidlinux.org/config/bluetooth.html), [session/seat management](https://docs.voidlinux.org/config/session-management.html), [Wayland](https://docs.voidlinux.org/config/graphical-session/wayland.html).
- Void Handbook: [NetworkManager](https://docs.voidlinux.org/config/network/networkmanager.html), [portals](https://docs.voidlinux.org/config/graphical-session/portals.html), [KDE](https://docs.voidlinux.org/config/graphical-session/kde.html).
- Noctalia Greeter: [installation](https://github.com/noctalia-dev/noctalia-greeter/blob/main/docs/user/installation.md) and [packaging](https://github.com/noctalia-dev/noctalia-greeter/blob/main/PACKAGING.md).
- Greeters: [greetd](https://git.sr.ht/~kennylevinsen/greetd), [tuigreet](https://github.com/tuigreet/tuigreet), [SDDM](https://github.com/sddm/sddm) and [Noctalia Greeter's keyboard settings](https://github.com/noctalia-dev/noctalia-greeter/blob/main/docs/user/input.md).
- Keyboard: Void Handbook, [rc.conf](https://docs.voidlinux.org/config/rc-files.html); [void-installer](https://github.com/void-linux/void-mklive/blob/master/installer.sh), which sets `KEYMAP` the same way; [KWin](https://github.com/KDE/kwin/blob/v6.8.4/src/xkb.cpp); initramfs keymap in [mkinitcpio](https://github.com/archlinux/mkinitcpio/blob/v41/install/keymap) and [dracut](https://github.com/dracut-ng/dracut-ng/blob/112/modules.d/20i18n/module-setup.sh).
- Void Handbook: [XBPS repositories](https://docs.voidlinux.org/xbps/repositories/index.html), [configuration precedence / changing mirrors](https://docs.voidlinux.org/xbps/repositories/mirrors/changing.html).
- Official [Void package templates](https://github.com/void-linux/void-packages/tree/818cc6ea4ef4b9667e430270adc1451874053e11/srcpkgs) checked for current package names/subpackages, services and examples.
- Niri: [important software / portals](https://niri-wm.github.io/niri/Important-Software.html), [session startup](https://niri-wm.github.io/niri/Getting-Started.html), [portal defaults](https://github.com/niri-wm/niri/blob/main/resources/niri-portals.conf), [default configuration](https://github.com/niri-wm/niri/blob/v26.04/resources/default-config.kdl) and [key bindings](https://niri-wm.github.io/niri/Configuration%3A-Key-Bindings.html); [Noctalia settings for Niri](https://github.com/noctalia-dev/noctalia/blob/main/docs/user/compositor-settings/niri.mdx).
- Umbriel: [configuration](https://github.com/noctalia-dev/umbriel/blob/main/docs/user/configuration.md), [getting started](https://github.com/noctalia-dev/umbriel/blob/main/docs/user/getting-started.md) and [Noctalia settings for Umbriel](https://github.com/noctalia-dev/noctalia/blob/main/docs/user/compositor-settings/umbriel.mdx) and [for Sway](https://github.com/noctalia-dev/noctalia/blob/main/docs/user/compositor-settings/sway-scroll.mdx); [UniversalRepository](https://github.com/universalrepository/packages).
- Turnstile: [configuration syntax](https://github.com/chimera-linux/turnstile/blob/v0.1.11/turnstiled.conf.in), [boolean parser](https://github.com/chimera-linux/turnstile/blob/v0.1.11/src/cfg_utils.cc), matching the version in Void's package template.

## License and acknowledgments

See [LICENSE](../LICENSE). Thanks to [Void Linux](https://voidlinux.org/), [Niri](https://github.com/niri-wm/niri), [Noctalia](https://github.com/noctalia-dev/noctalia), [Umbriel](https://github.com/noctalia-dev/umbriel), [Sway](https://swaywm.org/), [KDE Plasma](https://kde.org/plasma-desktop), [SDDM](https://github.com/sddm/sddm) and [tuigreet](https://github.com/tuigreet/tuigreet).
