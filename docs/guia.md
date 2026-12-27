# Guía completa

[English](guide.md) | [Volver al README](../README.es.md)

Script minimalista e interactivo de post-instalación de Void Linux. Eliges por separado el gestor de ventanas (Niri, Sway, Umbriel), el entorno (Noctalia, KDE Plasma) y el greeter (Noctalia Greeter, SDDM, tuigreet): Niri + Noctalia, Umbriel + Noctalia, varios a la vez o un gestor de ventanas solo. Pregunta en español o en inglés y pone el teclado que elijas. Conserva `set -euo pipefail` y permite `--dry-run`.

## Requisitos e instalación

Necesitas Void Linux, internet, ejecución como root, un usuario de escritorio no-root y terminal interactiva (`/dev/tty`), también para simulaciones y confirmaciones. En imágenes antiguas, actualiza XBPS con `sudo xbps-install -Su xbps` si el gestor lo exige y después todo el sistema con `sudo xbps-install -Su` antes de instalar el escritorio. Revisa el script antes de ejecutarlo.

Un Void recién instalado no trae `git` ni `curl`, así que la primera orden instala el que necesita cada método.

```bash
sudo xbps-install -S git
git clone https://github.com/SirOtter0/void-desktop-setup.git
cd void-desktop-setup
sudo ./void-desktop-setup.sh
```

También se mantiene la instalación rápida:

```bash
sudo xbps-install -S curl
curl -sL https://raw.githubusercontent.com/SirOtter0/void-desktop-setup/main/void-desktop-setup.sh | sudo bash
```

Los prompts se leen de `/dev/tty`, incluso con el código canalizado a Bash. El usuario se determina normalmente mediante `SUDO_USER` o la sesión de login.

Para incluir el fondo, instala mediante Git y mantén `void-desktop-setup-default.jpg` junto al script. La orden canalizada solo descarga el script; si la imagen no está disponible localmente ni instalada previamente, se omite la configuración del fondo.

## Preguntas y resumen

Todas las preguntas van al principio. Después del idioma y el teclado, el gestor de ventanas, el entorno y el greeter se eligen por separado:

| Pregunta | Opciones |
| --- | --- |
| Idioma (un solo número) | `1` inglés, `2` español. Todo lo que muestra el script a partir de ahí sale en ese idioma; XBPS escribe en inglés. El idioma del sistema no cambia |
| [Teclado](#teclado) (un solo número) | `1` español (España), `2` español (Latinoamérica), `3` inglés (EE. UU.), `4` inglés (Reino Unido), `5` francés, `6` alemán, `7` italiano, `8` portugués (Portugal), `9` portugués (Brasil) |
| Gestor de ventanas (uno o varios números) | `1` Niri, `2` Sway, `3` Umbriel |
| Entorno (uno o varios números) | `1` Noctalia: barra, lanzador y paneles para los gestores de ventanas elegidos<br>`2` KDE Plasma: escritorio completo con su propio gestor de ventanas, en una sesión aparte |
| [Greeter](#pantalla-de-inicio-de-sesión-greeter), la pantalla de inicio de sesión (un solo número) | `1` Noctalia Greeter, `2` SDDM, `3` tuigreet |

En las dos primeras, Enter toma la opción que aparece en pantalla: el idioma del sistema y el teclado que ya usa la consola.

Por ejemplo, responder `1 3`, `1` y `1` a las otras tres instala Niri + Noctalia y Umbriel + Noctalia con Noctalia Greeter, donde eliges uno al iniciar sesión. En estas tres, pulsa Enter para dejar la pregunta vacía: sin gestor de ventanas si solo quieres KDE Plasma, sin entorno si solo quieres el gestor de ventanas, o sin greeter si prefieres iniciar sesión en la consola. Para instalar todos los escritorios, responde `1 2 3` y `1 2`. Noctalia necesita al menos un gestor de ventanas.

Si una respuesta no es válida, se vuelve a preguntar. Después el script muestra lo que va a hacer y espera:

```text
Resumen
  GPU:                   Intel Corporation UHD Graphics 620
  Gestores de ventanas:  Niri, Umbriel
  Entorno:               Noctalia
  Greeter:               Noctalia Greeter
  Teclado:               Español (España)
  Repositorio:           añade UniversalRepository
  Red:                   sin cambios

  ¿Empezar la instalación? (s/N):
```

En las preguntas de sí o no, Enter significa no, y `s` o `y` (también `si`, `sí`, `yes`) significa sí. Al cancelar no se instala nada y el script termina con código 1. El único paquete que puede instalarse antes es `pciutils`, si falta `lspci`, porque hace falta para detectar la GPU. Tras confirmar, la única pregunta que queda es si confías en la clave del repositorio añadido; XBPS la hace antes de descargar nada.

Al terminar, el script repite todos los avisos, con las líneas u órdenes que haya que copiar, porque en una consola de texto no se puede volver atrás para leerlos.

## Teclado

Una sola respuesta pone el teclado en todos los sitios donde escribes:

| Dónde | Qué escribe el script |
| --- | --- |
| Pantalla de inicio de sesión: Noctalia Greeter o SDDM, o LightDM, LXDM, SLiM o XDM si ya estaban activados | `/etc/X11/xorg.conf.d/00-keyboard.conf`, que también lee cualquier sesión Xorg |
| Consola y tuigreet | `KEYMAP` en `/etc/rc.conf`, que se aplica en el próximo arranque |
| Niri, Sway y Umbriel | El teclado en la configuración nueva |
| KDE Plasma | Un `~/.config/kxkbrc` nuevo |

Enter toma el teclado que ya usa la consola. Si no hay ninguno configurado, o es el estadounidense, decide el idioma del script: español (España) o inglés (EE. UU.).

Se conserva lo que ya tenías: las configuraciones de escritorio existentes, un teclado definido en otros archivos de Xorg y un mapa de consola que no sea uno de estos teclados. El script dice qué conserva y, salvo en Xorg, qué línea pone el teclado que has elegido. Si el tuyo no está en la lista, elige el más parecido y cambia después el código en esos archivos y, en Niri, los [atajos](#atajos-de-niri) con símbolos. Para cambiarlo más adelante, vuelve a ejecutar el script: actualiza la pantalla de inicio de sesión y la consola.

Un teclado definido en `[keyboard]`, en el `greeter.toml` de Noctalia Greeter, tiene prioridad sobre el archivo de Xorg. SDDM muestra `us` hasta que pulsas una tecla, aunque ya usa el teclado que has elegido.

Con otro teclado, los símbolos de tu contraseña pueden estar en otras teclas. Lo mismo ocurre con la clave de un disco cifrado si usas mkinitcpio con su hook `keymap`, que lee `KEYMAP` de `/etc/rc.conf` al generar el initramfs. dracut, el que Void trae por defecto, no lee ese archivo.

## Atajos de Niri

Las configuraciones nuevas de Niri traen los atajos de [su configuración de serie](https://niri-wm.github.io/niri/Getting-Started.html#main-default-hotkeys), escritos para el teclado que elijas. No están los que usan programas que el script no instala, como el bloqueo de pantalla. `Mod` es la tecla Super (Windows). Estos son los principales:

| Atajo | Qué hace |
| --- | --- |
| `Mod+?` | Muestra la lista de los atajos principales |
| `Mod+Return` | Abre la terminal (Kitty) |
| `Mod+D` o `Mod+Shift+E` | Abre el lanzador (Fuzzel) |
| `Mod+Q` | Cierra la ventana |
| `Mod` + flechas | Va a otra ventana; si añades `Ctrl`, mueve la ventana |
| De `Mod+1` a `Mod+9`, `Mod+Re Pág`, `Mod+Av Pág` | Va a otro espacio de trabajo; si añades `Ctrl`, lleva allí la ventana |
| `Mod+O` | Muestra todas las ventanas y espacios de trabajo |
| `Mod+[`, `Mod+]` | Mete la ventana en la columna de ese lado, o la saca de la que comparte |
| `Mod+-`, `Mod++`, `Mod+R` | Cambia el ancho |
| `Mod+F`, `Mod+Shift+F` | Todo el ancho, pantalla completa |
| `Mod+V` | Hace flotar la ventana, o la devuelve a su sitio |
| `Impr Pant` | Hace una captura de pantalla |
| `Ctrl+Alt+Supr` | Sale de Niri, confirmando con Enter |

Los símbolos se escriben como siempre en tu teclado: en uno español, `Mod+[` es `Mod`, `AltGr` y la tecla a la derecha de la P. La lista de Niri llama `Mod5` a AltGr. En un teclado francés, los números no necesitan Mayús, y `Mod+)` sustituye a `Mod+-`, que comparte tecla con el 6.

En la configuración de serie de Niri, `Mod+Shift+E` también sirve para salir. Aquí abre el lanzador, como en la configuración de Umbriel.

Con Noctalia, las teclas de volumen, micrófono, multimedia y brillo pasan por él. Sin Noctalia, las de volumen y micrófono usan `wpctl`, y las multimedia y de brillo no hacen nada.

Una configuración que ya existe se conserva. Si no tiene atajos para moverte entre ventanas, como las que escribían las versiones anteriores, el script muestra una orden que le cambia el nombre: ejecútala y después vuelve a ejecutar el script.

## Pantalla de inicio de sesión (greeter)

El greeter es la pantalla de inicio de sesión. Solo puede funcionar uno, así que esta pregunta admite un único número. No depende de los escritorios que elijas: cada greeter muestra todas las sesiones Wayland instaladas.

| Opción | Descripción | Paquetes |
| --- | --- | --- |
| `1` Noctalia Greeter | Gráfico, del proyecto Noctalia; también funciona sin Noctalia | `greetd noctalia-greeter` |
| `2` SDDM | Gráfico, el habitual de KDE. Su pantalla de inicio de sesión funciona sobre Xorg, que se instala con él | `sddm xorg-minimal` |
| `3` tuigreet | En modo texto, el más ligero. `F3` cambia la sesión y `F12` abre el menú de apagado | `greetd tuigreet` |
| Enter | Ninguno: inicias sesión en la consola y [arrancas la sesión desde ahí](#seats-sesiones-y-portales) | |

Si ya hay un gestor de login activado, Enter lo conserva. El script no añade un segundo y nunca desactiva el que está activo, porque eso cerraría la sesión que inició. Para cambiarlo, quita su servicio desde una consola de texto, por ejemplo con `sudo rm /var/service/sddm`, y vuelve a ejecutar el script. Noctalia Greeter y tuigreet funcionan los dos sobre greetd, así que para cambiar de uno a otro basta con volver a ejecutarlo. `kde-plasma` también trae el paquete `sddm`, que queda desactivado si no eliges SDDM.

Para las sesiones originales de Niri y Sway, el script crea `/usr/local/share/wayland-sessions/niri.desktop` y `sway.desktop`, que arrancan el compositor con `dbus-run-session` y proporcionan así un bus D-Bus de usuario. También lo hace sin greeter, por si añades uno más tarde. Las sesiones de los paquetes de Umbriel (`start-umbriel`) y Plasma ya inician su propio bus, y tuigreet inicia uno para cada sesión. Se conservan las entradas locales existentes y las órdenes de inicio personalizadas.

Todos los greeters usan el [teclado](#teclado) que elijas.

## Fuentes y consentimiento para Noctalia

Niri, Sway, KDE (`kde-plasma`), SDDM y tuigreet usan paquetes oficiales de Void. Noctalia, Noctalia Greeter y [Umbriel](https://github.com/noctalia-dev/umbriel), el compositor Wayland propio de Noctalia, utilizan `https://universalrepo.pages.dev/void`: **repositorio de terceros no mantenido oficialmente por Void Linux**. Actualmente solo ofrece paquetes para x86_64 glibc.

Siempre se instala `dejavu-fonts-ttf`, porque un sistema mínimo puede no tener ninguna fuente para la terminal, el lanzador o Noctalia.

Al elegir Noctalia, Noctalia Greeter o Umbriel se solicita consentimiento explícito antes de añadirlo. Rechazarlo omite los tres y mantiene el resto de la selección. Si habías elegido Noctalia Greeter, se vuelve a preguntar por el greeter; si no queda ningún escritorio, se vuelven a preguntar los escritorios.

El repositorio se prepara justo después de confirmar. `xbps-install -S` lee la aprobación de claves desde el terminal interactivo sin `-y` y después se buscan los paquetes en los metadatos sincronizados, porque XBPS también termina sin error cuando un repositorio no responde. Si se rechaza la clave o no está disponible ninguno de los paquetes elegidos, el script elimina el archivo de repositorio que acaba de añadir (una clave rechazada bloquearía cualquier instalación posterior) y continúa con el resto, sin greeter si habías elegido Noctalia Greeter; si Umbriel era el único escritorio, se detiene porque no queda nada que instalar. Un repositorio que ya estuviera configurado nunca se modifica: si XBPS no puede usarlo, el script explica el problema y se detiene antes de instalar nada. `--dry-run` simula la misma decisión sin escribir archivos.

Si ya existe una entrada `repository=` activa para `https://universalrepo.pages.dev/void`, o para la dirección del proyecto en SourceForge `https://sourceforge.net/projects/universalrepository/files/void` (con barra final opcional), en `/etc/xbps.d/*.conf` o `/usr/share/xbps.d/*.conf`, se reutiliza sin duplicarla ni repetir la confirmación. Se ignoran archivos del sistema anulados por un archivo con el mismo nombre en `/etc/xbps.d`, como hace XBPS. Un archivo distinto existente en `/etc/xbps.d/10-universalrepository.conf` se conserva: se avisa y se omiten Noctalia, Noctalia Greeter y Umbriel. XBPS sigue comprobando las firmas y solicitando la importación de claves; pregunta incluso con `-y`, así que el script siempre lo conecta al terminal interactivo, también en la instalación canalizada.

Esta URL sigue la [documentación actual de instalación de Noctalia](https://docs.noctalia.dev/noctalia/getting-started/installation/#void). Si se encuentra una entrada activa de `repo.voiders.dev`, el script omite Noctalia, Noctalia Greeter y Umbriel y solicita migrarla, incluso si también está presente el repositorio nuevo. No borra ni reescribe configuraciones de repositorios. Haz una copia y migra la entrada antigua manualmente antes de repetir la ejecución; cambiar de repositorio no requiere actualizar paquetes instalados.

## Drivers y Vulkan

Se detectan controladores VGA, 3D y Display por su clase PCI con `lspci -nn`, de modo que una tarjeta de sonido o un SSD con "3D" en el nombre no se toma por una GPU. Si hay varias GPU, puedes seleccionar la dedicada, la integrada (Intel o AMD) o ambas; ambas instala los drivers de los fabricantes detectados.

| GPU | Paquetes / selección |
| --- | --- |
| AMD | `mesa-dri vulkan-loader mesa-vulkan-radeon mesa-vaapi linux-firmware-amd` |
| Intel | `mesa-dri vulkan-loader mesa-vulkan-intel intel-video-accel linux-firmware-intel libvdpau-va-gl`, más selección VA-API |
| NVIDIA Turing y posteriores | `nvidia`, incluida RTX 4060 Ti (Ada) |
| NVIDIA Maxwell, Pascal y Volta | `nvidia580`, incluida GP107M / GTX 1050 Mobile (Pascal) |
| NVIDIA Kepler | `nvidia470` |
| NVIDIA Fermi | `nvidia390` |
| NVIDIA Tesla o anteriores, generación indeterminada o generaciones incompatibles mezcladas | Fallback Mesa/Nouveau: `mesa-dri vulkan-loader` |
| GPU desconocida o ausente | `mesa-dri vulkan-loader` |

La selección NVIDIA usa codenames conocidos (TU/GA/AD/GH/GB, GM/GP/GV, GK, GF) y nombres modernos inequívocos GeForce RTX 20–50 / GTX 16. Un nombre ambiguo como GT 730 sin codename no selecciona una rama legacy. Los codenames futuros desconocidos también usan fallback.

Las ramas reconocidas añaden `void-repo-nonfree`, el paquete `<driver>-opencl` correspondiente y `vulkan-loader`. `nvidia-settings` viene incluido en el driver; no se instala un paquete independiente con ese nombre. Fuera de `--dry-run`, se verifica que la rama exista en los metadatos XBPS sincronizados. Si no está disponible, se usa Mesa/Nouveau. Una rama NVIDIA distinta ya instalada se conserva y exige migración manual.

Para ramas con DRM compatible se crea, si no existe, `/etc/modprobe.d/nvidia-modeset.conf` con `options nvidia-drm modeset=1`. No se modifica la línea del kernel ni se añade esa opción para `nvidia390`. **`nvidia470` y `nvidia390` carecen del soporte GBM necesario para Niri/Sway/Umbriel**: usa Nouveau o una sesión X11 compatible.

Intel usa `libva-intel-driver` (`i965`) para los ID PCI que `iHD` no admite (GPU anteriores a Broadwell y Cherry Trail, según la tabla de ID del kernel Linux) y para los nombres que reconoce la heurística HD/GMA/generación existente. Las demás GPU Intel usan `intel-media-driver` (`iHD`). Un perfil nuevo `/etc/profile.d/intel-gpu.sh` selecciona VA-API y `VDPAU_DRIVER=va_gl`; los perfiles existentes se conservan.

## PipeWire y Bluetooth

Se instalan `pipewire wireplumber alsa-pipewire bluez libspa-bluetooth`. `libspa-bluetooth` es el paquete actual de Void para audio Bluetooth con PipeWire. Se activa `bluetoothd` y se añade el usuario a `bluetooth`; el emparejamiento y la elección de perfiles se hacen en la sesión del usuario.

PipeWire, WirePlumber y pipewire-pulse funcionan **en la sesión del usuario**; no se añaden servicios runit globales de audio. Siguiendo el Handbook, se crean enlaces ausentes:

- `~/.config/pipewire/pipewire.conf.d/10-wireplumber.conf` → `/usr/share/examples/wireplumber/10-wireplumber.conf`.
- `~/.config/pipewire/pipewire.conf.d/20-pipewire-pulse.conf` → `/usr/share/examples/pipewire/20-pipewire-pulse.conf`.
- `/etc/alsa/conf.d/50-pipewire.conf` y `99-pipewire-default.conf` → sus archivos en `/usr/share/alsa/alsa.conf.d/`.

PipeWire inicia WirePlumber y la interfaz PulseAudio en el orden recomendado. Quedan preparadas las interfaces para aplicaciones PulseAudio y ALSA.

Todos los escritorios arrancan PipeWire con `/usr/local/bin/void-desktop-pipewire`, que escribe el script. Al cerrar una sesión iniciada en la consola, su PipeWire sigue en marcha. Ha perdido el bus D-Bus de esa sesión y, con él, los dispositivos de sonido, pero no deja que la siguiente sesión arranque el suyo, y esta se quedaría sin sonido. El lanzador detiene antes ese PipeWire; si su sesión sigue abierta, no lo toca.

Plasma arranca el lanzador desde un `~/.config/autostart/pipewire.desktop` nuevo. Las configuraciones nuevas de Niri usan `spawn-at-startup`. Las nuevas de Sway incluyen `/etc/sway/config`, asignan `Mod+Return` y `Mod+d` a Kitty y Fuzzel, que sí se instalan (la configuración original espera foot y wmenu), arrancan el lanzador e importan el entorno Wayland a D-Bus; con Noctalia, además lo arrancan y ocultan la barra de la configuración original. Las nuevas de Umbriel incluyen `/usr/share/umbriel/config.toml`, del paquete, y arrancan mediante `autostart` el lanzador y, si se ha elegido, Noctalia. Si ya hay configuración del compositor, se conserva. Cuando le falta el lanzador, el paso del entorno a D-Bus en Sway, o Noctalia si lo añades más tarde, el script muestra las líneas que necesita.

Si está instalado `pulseaudio` o existe un servicio global de audio, se avisa y se omite añadir arranque automático. Detén/desinstala PulseAudio y migra los servicios globales manualmente antes de usar PipeWire. Las configuraciones personalizadas y enlaces diferentes se conservan y pueden necesitar reconciliación. Si faltan los ejemplos de paquetes necesarios, también se omite el arranque automático.

## Seats, sesiones y portales

Por defecto se usan `elogind`, `dbus` y `wireplumber-elogind`: proporcionan acceso al seat, sesiones y `XDG_RUNTIME_DIR` para Niri, Sway, Umbriel y Plasma. No se añade seatd ni se necesitan grupos amplios de acceso a dispositivos en esta opción.

elogind funciona sin su propio servicio: los archivos PAM de Void y los gestores de login lo arrancan por D-Bus. Con el servicio también activado, encontraría elogind ya en marcha, fallaría y se reiniciaría sin parar, llenando las consolas de avisos. Las versiones anteriores de este script lo activaban; si el servicio ya está activado, el script lo conserva y explica cómo quitarlo si eso ocurre. También avisa cuando `acpid` está activado, como puede dejarlo el instalador de Void: los dos responden a la tapa y al botón de encendido, así que un portátil puede suspenderse dos veces.

El script distingue el paquete elogind instalado de los servicios `elogind`, `seatd` y `turnstiled` habilitados, e informa cada estado por separado. Habilitado significa que existe una entrada runit; no demuestra que el daemon esté ejecutándose ni gestionando la sesión actual. Elogind normalmente arranca mediante D-Bus: revisa la sesión real cuando corresponda.

Para Niri/Sway/Umbriel se conserva una pila seatd/turnstile habilitada salvo que elogind ya esté en uso: su servicio está habilitado o está instalado `wireplumber-elogind`, que este script instala con él. **El paquete elogind por sí solo no cuenta.** Se instalan/activan los componentes que falten y se añade el usuario a `_seatd`, `audio` y `video`. Seatd gestiona seats; turnstile proporciona directorios de runtime y sesiones. Si elogind está en uso y seatd está habilitado, se conservan ambos y se prepara el grupo `_seatd`; no se añade otro servicio turnstile.

El Handbook actual permite turnstile con o sin elogind. Si turnstile está habilitado y elogind está en uso, se comprueba `/etc/turnstile/turnstiled.conf` buscando un `manage_rundir = no` inequívoco, dejando la gestión del runtime a elogind. Nunca se modifica ese archivo ni se eliminan/reinician servicios de sesión existentes. Configuración ausente/no legible, asignaciones duplicadas, valores inválidos o líneas demasiado largas producen una advertencia clara: se conserva la combinación ya habilitada sin abortar. Se exige una única asignación explícita `no`, sensible a mayúsculas y permitiendo espacios; una línea comentada o `no # comentario` no confirma la opción. Verifica que el daemon haya cargado esa configuración antes de iniciar otra sesión. La coexistencia está admitida actualmente y puede cambiar en futuras versiones de Void.

KDE utiliza elogind. Se conserva seatd porque la gestión de seats es independiente. Si turnstile está habilitado y elogind aún no está en uso, se exige el mismo `manage_rundir = no` confirmado antes de introducir elogind; si no, se avisa y se detiene antes de instalar KDE o cambiar servicios de sesión para permitir una reconciliación manual. Tener el paquete elogind instalado no provoca esa detención por sí solo. Si elogind ya está en uso, continúa la instalación KDE, advirtiendo de cualquier configuración de runtime desconocida/conflictiva que deba corregirse manualmente. El servicio de SDDM también arranca elogind si está instalado, así que elegir SDDM con turnstile habilitado muestra el mismo aviso.

La sesión gráfica necesita **D-Bus de usuario** y `XDG_RUNTIME_DIR`. Desde una TTY con elogind:

```bash
dbus-run-session niri --session
dbus-run-session sway
start-umbriel  # inicia su propio bus de usuario
dbus-run-session startplasma-wayland
```

Desde un [greeter](#pantalla-de-inicio-de-sesión-greeter), las entradas de sesión ya se encargan de ese bus.

| Escritorio | Backends y configuración de portales |
| --- | --- |
| KDE Plasma | `xdg-desktop-portal-kde` + GTK como fallback; selección del paquete KDE |
| Sway | `xdg-desktop-portal-wlr` + GTK; `sway-portals.conf` dirige capturas/screencasting a wlroots y el resto a GTK |
| Niri | `xdg-desktop-portal-gnome` + GTK; `niri-portals.conf` usa GTK para acceso, notificaciones y archivos, evitando exigir Nautilus; instala también `gnome-keyring` para Secret |
| Umbriel | `xdg-desktop-portal-umbriel` + GTK; se usa el `umbriel-portals.conf` del propio paquete y no se escribe ningún archivo de usuario |

Siempre se instalan `xdg-desktop-portal` y `xdg-desktop-portal-gtk`. Solo se añaden backends para los escritorios seleccionados; seleccionar todos instala los de cada escritorio con sus rutas específicas. Se conservan las configuraciones existentes. Niri necesita arrancar como sesión (`--session`); la configuración Sway generada importa `WAYLAND_DISPLAY` y `XDG_CURRENT_DESKTOP=sway`. No se configura automáticamente el desbloqueo del keyring ni su integración PAM.

## NetworkManager y servicios

NetworkManager es opcional. Se instalan `NetworkManager network-manager-applet`, se añade el usuario a `network` y se activa D-Bus antes de NetworkManager.

Se buscan entradas runit activadas de `dhcpcd`, `wpa_supplicant` (incluidas variantes por interfaz), `dhclient`, `udhcpc`, `iwd`, ConnMan y wicd. Si existen conflictos, se exige una confirmación independiente antes de detenerlos/desactivarlos y el resumen los enumera. Se advierte de que puede cortarse la conexión, incluido SSH, y de que habrá que configurar la conexión nueva.

Las descargas terminan antes de migrar. Solo se eliminan enlaces de servicio tras completar `sv down`; los paquetes/configuraciones permanecen. Rechazar conserva la red existente y omite NetworkManager. Directorios de servicio personalizados o entradas ausentes/personalizadas de NetworkManager/D-Bus requieren migración manual. Un fallo al detener conserva los enlaces originales, intenta reiniciar los servicios ya detenidos y aborta antes de activar NetworkManager. Si falla la creación del enlace de NetworkManager, se intenta restaurar los enlaces anteriores y reiniciar sus servicios. Un archivo runit `down` de NetworkManager/D-Bus también conserva la red existente. La segunda ejecución no repite la migración y `--dry-run` solo la describe.

La detección cubre `/var/service`: no detecta daemons lanzados por separado, nombres de servicio personalizados ni scripts de `rc.local`. Revísalos manualmente. El supplicant gestionado por NetworkManager vía D-Bus es distinto de un servicio runit `wpa_supplicant` independiente. No se convierten automáticamente credenciales/configuraciones de conexión.

Los demás servicios globales son `dbus`, `bluetoothd`, `seatd` y `turnstiled` si ya los usas en lugar de elogind, y el servicio del greeter que elijas (`greetd` o `sddm`), una vez configurado. El greeter espera al siguiente arranque, para no tapar la terminal antes del resumen final. Se informan y conservan servicios ausentes, entradas personalizadas y archivos runit `down` existentes.

## Preservación, idempotencia y simulación

Se conservan archivos, enlaces personalizados (incluidos los rotos), wallpapers y entradas de servicio. La pregunta del teclado solo cambia dos archivos que pueden existir ya: `/etc/rc.conf`, donde pone `KEYMAP`, y `00-keyboard.conf`, si lo escribió el script. En Plasma, el enlace que creaban las versiones anteriores para arrancar [PipeWire](#pipewire-y-bluetooth) se sustituye por un archivo que usa el lanzador. Los archivos idénticos y enlaces esperados se reutilizan. Los nuevos archivos/directorios de usuario pertenecen al usuario de escritorio; no se hace `chown` recursivo de árboles existentes. Se omiten paquetes ya instalados. Una migración con copia de respaldo es la configuración predeterminada reconocible de greetd (`agreety --cmd /bin/sh`): al elegir Noctalia Greeter o tuigreet, se guarda una copia única `config.toml.void-desktop-setup.bak` y se cambia su sesión a ese greeter. Si en otra ejecución eliges el otro, solo se sustituye la orden que escribió el script. Una configuración que ya arranca el greeter elegido se conserva, con tus propias opciones. Se mantiene la terminal virtual del paquete (`vt = 7`), porque los servicios agetty de Void ocupan tty1–tty6; se avisa si greetd comparte terminal con un agetty activado, como ocurre con el `vt = 1` que escribían versiones anteriores. Cualquier otra configuración personalizada, o una copia ya existente, impide la migración automática; se avisa y no se activa un servicio greetd nuevo.

Las configuraciones nuevas de Niri, Sway y Umbriel usan el [teclado](#teclado) que elijas. La de Niri es mínima, con sus [atajos habituales](#atajos-de-niri). La de Umbriel añade `Mod+Shift+E` para Fuzzel a los atajos del paquete, como `Mod+Return` (Kitty), `Mod` solo (lanzador de Noctalia), `Mod+Q` (cerrar ventana) y `Mod+Escape` (salir, confirmando con Enter). Sin Noctalia, al pulsar únicamente `Mod` se abre Fuzzel y las teclas de volumen usan `wpctl`; las teclas multimedia y de brillo del paquete necesitan Noctalia. En Niri, Noctalia arranca con `noctalia --daemon` si existe el binario. Noctalia Greeter utiliza `noctalia-greeter-session`, y los dos greeters de greetd usan una cuenta `_greeter` o `greeter` existente. El directorio de estado de Noctalia Greeter y el nuevo `greeter.toml` se crean con esa cuenta como propietaria; las configuraciones personalizadas se conservan.

Para un perfil nuevo de Noctalia, se instala el JPEG incluido en `/usr/share/backgrounds/` y se selecciona mediante `~/.config/noctalia/00-void-desktop-setup.toml`. Si ya hay archivos TOML, el antiguo `settings.json` o ajustes de la interfaz en `~/.local/state/noctalia/settings.toml`, se conservan y no se añade esa configuración. Noctalia Greeter recibe la misma imagen, con o sin Noctalia, con `fill_mode = "crop"` y una paleta Synced completa, necesaria en Greeter 1.2.1. Un archivo del paquete con solo comentarios o la configuración mínima del fondo generada por versiones anteriores del script se actualizan una vez, con copia `greeter.toml.void-desktop-setup.bak`; otras configuraciones y enlaces se conservan.

```bash
sudo ./void-desktop-setup.sh --dry-run
```

El modo de simulación hace todas las preguntas, incluida la confirmación final, y lee el estado de paquetes/servicios, pero no ejecuta órdenes que modifiquen el sistema ni escribe archivos. Si un paquete todavía no está instalado, algunas comprobaciones de disponibilidad de servicios/ejemplos solo se pueden resolver con una instalación real.

## Tests y validación pendiente

```bash
bash -n void-desktop-setup.sh tests/mock-smoke-tests.sh
bash tests/mock-smoke-tests.sh
shellcheck void-desktop-setup.sh tests/mock-smoke-tests.sh  # si está instalado
```

El harness simula paquetes, grupos y servicios; las operaciones reales de archivos quedan en directorios temporales. Las ejecuciones de aplicación cargan el script real y sustituyen las comprobaciones de plataforma; los dry runs directos y por entrada estándar prueban la entrada normal, incluido el permiso de ejecución y la instalación canalizada. Se cubren Intel/AMD, generaciones NVIDIA, GPU desconocidas/mezcladas, combinaciones de gestor de ventanas, entorno y greeter, los dos idiomas, todos los teclados y sus atajos de Niri, respuestas no válidas y cancelación, audio/Bluetooth/Vulkan, alternativas de sesión, red/conflictos/consentimiento/fallos, Noctalia, fallos del repositorio, configuraciones/enlaces personalizados, segunda ejecución y snapshots de dry run. Las entradas tienen timeout para evitar bloqueos.

La ruta Niri + Noctalia se instaló en una VM live de Void con QEMU el 2026-10-04. El 2026-10-10 se verificaron el acceso gráfico, la sesión Niri con D-Bus de usuario, Noctalia, Kitty y el fondo incluido tanto en el greeter como en el escritorio, con KVM y VirtIO OpenGL. La configuración generada pasó `niri validate` y `noctalia config validate`.

El 2026-12-25 y el 2026-12-26 se ejecutó el script en Void instalado en disco (x86_64 glibc), en VM de QEMU con renderizado por software. Cada una de estas combinaciones se instaló, se reinició y se usó desde su pantalla de inicio de sesión:

| Gestor de ventanas y entorno | Greeter | Además |
| --- | --- | --- |
| Niri, Sway y Umbriel + Noctalia | Noctalia Greeter | |
| Sway | tuigreet | Teclado latinoamericano, mensajes en inglés |
| KDE Plasma | SDDM | NetworkManager en lugar de dhcpcd |
| Niri, Sway y Umbriel + Noctalia, y KDE Plasma | SDDM | NetworkManager en lugar de dhcpcd; instalado con la versión anterior y después actualizado |

Todas las sesiones tenían un bus D-Bus de usuario, la tarjeta de sonido en `wpctl status`, portales que respondían y el teclado elegido. Cada greeter mostró todas las sesiones una sola vez, aceptó una contraseña que necesita ese teclado y volvió al cerrar la sesión. El teclado de la consola y NetworkManager seguían en su sitio tras reiniciar, y una segunda ejecución no cambió ningún archivo. Los cuatro escritorios también arrancaron uno tras otro desde la consola, sin greeter.

En la primera VM, un teclado virtual pulsó todos los [atajos de Niri](#atajos-de-niri) en cada uno de los nueve teclados, y Niri 26.04 ejecutó siempre la acción correcta. En el español se comprobó además el efecto de los atajos de esa tabla y de las teclas de volumen y micrófono, estas últimas con y sin Noctalia.

Fuera de Void se comprobaron, con los archivos que genera el script: Umbriel sin Noctalia en una VM de QEMU, donde el lanzador y las teclas de volumen llamaron a Fuzzel y `wpctl`; la configuración del repositorio (clave aceptada o rechazada, repositorio inaccesible, cancelación) con XBPS real y repositorios locales firmados de prueba; y los nueve teclados en libxkbcommon 1.13.2 y kbd 2.9.0, las versiones de Void.

Queda por comprobar:

- GPU reales: los drivers de Intel, AMD y NVIDIA, DKMS de NVIDIA con el kernel/headers reales, DRM/KMS y login en RTX 4060 Ti. Los paquetes NVIDIA nonfree tienen restricciones de arquitectura/libc.
- Paquetes XBPS para otras arquitecturas y para musl.
- Sonido audible, aplicaciones ALSA, emparejamiento Bluetooth y reproducción/micrófono/cambio de perfiles de auriculares.
- Wi-Fi con NetworkManager: credenciales y reconexión.
- Las teclas multimedia y de brillo: las VM no tenían reproductor ni pantalla con brillo ajustable.
- Compartir pantalla y diálogos de archivos desde aplicaciones reales, y la tapa y la suspensión en un portátil.

El fallback Nouveau no elimina paquetes NVIDIA/blacklists anteriores ni garantiza Vulkan. Los drivers legacy pueden fallar con kernels recientes y no garantizan compatibilidad con todos los compositores Wayland. Conservar configuración personalizada puede requerir integración manual aunque el script termine.

## Fuentes y licencia

La sección [Documentation consulted](guide.md#documentation-consulted) enlaza todas las páginas oficiales del Handbook, los templates de paquetes de Void contrastados y la documentación de Niri y Umbriel utilizada. Consulta [LICENSE](../LICENSE). Agradecimientos a Void Linux, Niri, Noctalia, Umbriel, Sway, KDE Plasma, SDDM y tuigreet.
