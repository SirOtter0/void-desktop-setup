<p align="center"><img src="docs/assets/hero.svg" alt="Void Linux Desktop Setup: Niri, Sway, Umbriel, Noctalia and KDE Plasma" width="100%"></p>

<p align="center"><b>English</b> · <a href="README.es.md">Español</a> · <a href="docs/guide.md">Full guide</a></p>

From a fresh Void Linux to a working Wayland desktop. Answer a few questions, check the summary and confirm; until then, no desktop is installed.

<p align="center"><img src="docs/assets/demo-en.gif" alt="The script asks for the language, keyboard, window managers, environment, greeter and network, shows a summary and installs Niri and Umbriel with Noctalia" width="800"></p>
<p align="center"><sub>The script's real messages, recorded with simulated packages. A real installation also shows the XBPS downloads.</sub></p>

## Install

Update the system first with `sudo xbps-install -Su`. Then, as your normal user:

```bash
sudo xbps-install -S git
git clone https://github.com/SirOtter0/void-desktop-setup.git
cd void-desktop-setup
sudo ./void-desktop-setup.sh
```

To see what it would do without changing anything, add `--dry-run`.

<details>
<summary>Without Git, in one command</summary>

```bash
sudo xbps-install -S curl
curl -sL https://raw.githubusercontent.com/SirOtter0/void-desktop-setup/main/void-desktop-setup.sh | sudo bash
```

This way the wallpaper is not included.

</details>

## Mix and match

| Window manager | Environment | Login screen |
| --- | --- | --- |
| **Niri** | **Noctalia** ¹: bar, launcher and panels | **Noctalia Greeter** ¹: graphical |
| **Sway** | **KDE Plasma**: full desktop, with its own window manager | **SDDM**: graphical, KDE's usual one |
| **Umbriel** ¹ | | **tuigreet**: text mode, the lightest |

Choose several window managers and environments at once, or leave a question empty. Only one login screen can run.

¹ From [UniversalRepository](https://github.com/universalrepository/packages), a **third-party repository not maintained by Void Linux**, for x86_64 glibc only. The script asks before adding it.

## Also included

- 🎮 **Graphics:** detects Intel, AMD and NVIDIA GPUs and picks [their drivers](docs/guide.md#gpu-drivers-and-vulkan).
- 🔊 **Sound and Bluetooth:** [PipeWire](docs/guide.md#pipewire-and-bluetooth), ready in every desktop.
- ⌨️ **Keyboard:** [nine layouts](docs/guide.md#keyboard), for the login screen, the console and the desktops.
- 🌐 **Network:** [NetworkManager](docs/guide.md#networkmanager-and-services), if you want it.
- 🛟 **Your files:** [existing configurations are kept](docs/guide.md#configuration-preservation-and-dry-run).

## First steps in Niri

`Mod` is the Super (Windows) key.

| Keys | What they do |
| --- | --- |
| <kbd>Mod</kbd> <kbd>?</kbd> | Show the shortcuts |
| <kbd>Mod</kbd> <kbd>Return</kbd> | Terminal |
| <kbd>Mod</kbd> <kbd>D</kbd> | Launcher |
| <kbd>Mod</kbd> <kbd>←</kbd> <kbd>→</kbd> | Go to another window |
| <kbd>Mod</kbd> <kbd>Q</kbd> | Close the window |

[All the main shortcuts](docs/guide.md#niri-shortcuts)

## Good to know

Every desktop and login screen has been tested on Void in virtual machines, but the drivers have not been tested on real GPUs yet. See [what has been checked and what remains](docs/guide.md#tests-and-remaining-validation).

---

Wallpaper and banner art by [Guweiz](https://x.com/ttguweiz) ([source](https://wallhaven.cc/w/rdwjj7)). All rights belong to the artist; the GPL license of this project does not cover it.

[License](LICENSE) · Thanks to [Void Linux](https://voidlinux.org/), [Niri](https://github.com/niri-wm/niri), [Noctalia](https://github.com/noctalia-dev/noctalia), [Umbriel](https://github.com/noctalia-dev/umbriel), [Sway](https://swaywm.org/), [KDE Plasma](https://kde.org/plasma-desktop), [SDDM](https://github.com/sddm/sddm) and [tuigreet](https://github.com/tuigreet/tuigreet).
