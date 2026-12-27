<p align="center"><img src="docs/assets/hero.svg" alt="Void Linux Desktop Setup: Niri, Sway, Umbriel, Noctalia y KDE Plasma" width="100%"></p>

<p align="center"><a href="README.md">English</a> · <b>Español</b> · <a href="docs/guia.md">Guía completa</a></p>

De un Void Linux recién instalado a un escritorio Wayland listo para usar. Responde a unas preguntas, revisa el resumen y confirma; hasta entonces no se instala ningún escritorio.

<p align="center"><img src="docs/assets/demo-es.gif" alt="El script pregunta el idioma, el teclado, los gestores de ventanas, el entorno, el greeter y la red, muestra un resumen e instala Niri y Umbriel con Noctalia" width="800"></p>
<p align="center"><sub>Mensajes reales del script, grabados con paquetes simulados. Una instalación real muestra además las descargas de XBPS.</sub></p>

## Instalación

Actualiza antes el sistema con `sudo xbps-install -Su`. Después, con tu usuario normal:

```bash
sudo xbps-install -S git
git clone https://github.com/SirOtter0/void-desktop-setup.git
cd void-desktop-setup
sudo ./void-desktop-setup.sh
```

Para ver qué haría sin cambiar nada, añade `--dry-run`.

<details>
<summary>Sin Git, con una sola orden</summary>

```bash
sudo xbps-install -S curl
curl -sL https://raw.githubusercontent.com/SirOtter0/void-desktop-setup/main/void-desktop-setup.sh | sudo bash
```

Así no se incluye el fondo de pantalla.

</details>

## Combina a tu gusto

| Gestor de ventanas | Entorno | Inicio de sesión |
| --- | --- | --- |
| **Niri** | **Noctalia** ¹: barra, lanzador y paneles | **Noctalia Greeter** ¹: gráfico |
| **Sway** | **KDE Plasma**: escritorio completo, con su propio gestor de ventanas | **SDDM**: gráfico, el habitual de KDE |
| **Umbriel** ¹ | | **tuigreet**: en modo texto, el más ligero |

Puedes elegir varios gestores de ventanas y entornos a la vez, o dejar una pregunta vacía. Solo puede haber una pantalla de inicio de sesión.

¹ De [UniversalRepository](https://github.com/universalrepository/packages), un **repositorio de terceros no mantenido por Void Linux**, solo para x86_64 glibc. El script pregunta antes de añadirlo.

## También incluye

- 🎮 **Gráficos:** detecta las GPU Intel, AMD y NVIDIA y elige [sus drivers](docs/guia.md#drivers-y-vulkan).
- 🔊 **Sonido y Bluetooth:** [PipeWire](docs/guia.md#pipewire-y-bluetooth), preparado en todos los escritorios.
- ⌨️ **Teclado:** [nueve distribuciones](docs/guia.md#teclado), para el inicio de sesión, la consola y los escritorios.
- 🌐 **Red:** [NetworkManager](docs/guia.md#networkmanager-y-servicios), si lo quieres.
- 🛟 **Tus archivos:** [se conservan las configuraciones que ya tengas](docs/guia.md#preservación-idempotencia-y-simulación).

## Primeros pasos en Niri

`Mod` es la tecla Super (Windows).

| Teclas | Qué hacen |
| --- | --- |
| <kbd>Mod</kbd> <kbd>?</kbd> | Mostrar los atajos |
| <kbd>Mod</kbd> <kbd>Return</kbd> | Terminal |
| <kbd>Mod</kbd> <kbd>D</kbd> | Lanzador |
| <kbd>Mod</kbd> <kbd>←</kbd> <kbd>→</kbd> | Ir a otra ventana |
| <kbd>Mod</kbd> <kbd>Q</kbd> | Cerrar la ventana |

[Todos los atajos principales](docs/guia.md#atajos-de-niri)

## Ten en cuenta

Todos los escritorios y pantallas de inicio de sesión se han probado en Void con máquinas virtuales, pero los drivers aún no se han probado con GPU reales. Consulta [qué se ha comprobado y qué falta](docs/guia.md#tests-y-validación-pendiente).

---

Ilustración del fondo y del banner: [Guweiz](https://x.com/ttguweiz) ([fuente](https://wallhaven.cc/w/rdwjj7)). Todos los derechos son del artista; la licencia GPL de este proyecto no la cubre.

[Licencia](LICENSE) · Gracias a [Void Linux](https://voidlinux.org/), [Niri](https://github.com/niri-wm/niri), [Noctalia](https://github.com/noctalia-dev/noctalia), [Umbriel](https://github.com/noctalia-dev/umbriel), [Sway](https://swaywm.org/), [KDE Plasma](https://kde.org/plasma-desktop), [SDDM](https://github.com/sddm/sddm) y [tuigreet](https://github.com/tuigreet/tuigreet).
