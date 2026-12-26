<div align="center">
  <img src="docs/icon.png" width="140" alt="Icono de LumiMax">
  <h1>LumiMax ☀️</h1>
  <p><strong>Más brillo para tu MacBook Pro XDR. Gratis, para siempre.</strong></p>

  [![Licencia: MIT](https://img.shields.io/badge/licencia-MIT-2ea44f?style=for-the-badge)](LICENSE)
  [![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=for-the-badge&logo=apple&logoColor=white)](#-descarga-e-instalación)
  [![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-arm64-ff6f1a?style=for-the-badge&logo=apple&logoColor=white)](#-descarga-e-instalación)
  [![Precio: gratis](https://img.shields.io/badge/precio-gratis_%E2%9C%A8-ffb300?style=for-the-badge)](#-descarga-e-instalación)

  <a href="https://github.com/ivorsuarez/LumiMax/releases/latest"><img src="https://img.shields.io/badge/⬇️_Descargar_LumiMax_1.0-ff6b2c?style=for-the-badge" alt="Descargar LumiMax"></a>
</div>

---

**LumiMax** es una app gratuita de barra de menús que desbloquea todo el brillo de la pantalla **Liquid Retina XDR** de tu MacBook Pro (M1 Pro o posterior). macOS solo permite pasar de 500 nits cuando se muestra contenido HDR; LumiMax activa ese modo HDR a mano y deja que todo lo de tu pantalla brille hasta **1000 nits** ☀️.

Es una alternativa libre y sin pagos al estilo de BrightIntosh: sin cuentas, sin anuncios, sin suscripciones y sin enviar ningún dato a internet. 🔒

## 📸 Capturas

| 😴 Normal | ☀️ Brillo extra activado |
|:---:|:---:|
| <img src="docs/screenshots/panel.png" width="330" alt="Panel de LumiMax en estado normal"> | <img src="docs/screenshots/panel-active.png" width="330" alt="Panel de LumiMax con el brillo extra activado"> |
| Elige el nivel y los ajustes. | Un clic (o `⌘⌥B`) y hasta 1000 nits. |

## ✨ Qué hace

- ☀️ **Brillo extra de 500 a 1000 nits** — un deslizador de ×1.00 a ×2.00 para trabajar al sol, junto a una ventana o en cualquier sitio con mucha luz.
- 🖱️ **Vive en la barra de menús** — un sol ☀️ junto al reloj. Sin icono en el Dock ni ventanas que molesten.
- ⌨️ **Atajo global `⌘⌥B`** — activa o desactiva el brillo extra desde cualquier app al instante.
- 🔋 **Protección de batería** — apaga el brillo extra al usar batería o si baja del umbral que elijas (5–50 %).
- ⏱️ **Apagado automático** — sin límite, 15, 30, 60 o 120 minutos.
- 🚀 **Iniciar al arrancar** — arranca con el Mac sin que tengas que abrirlo.
- 🖥️ **Se recupera solo** — tras dormir el Mac, cambiar la resolución, cambiar de pantalla o de perfil de color.
- 🧯 **Apagado seguro** — restaura el color original al desactivar, al salir o si llega la señal de cierre.
- 🛡️ **Pausa con “Invertir colores”** — si tienes esa opción de Accesibilidad activa, LumiMax se pausa para no oscurecer la imagen.
- 🧩 **Gratis y abierto** — licencia MIT, código claro en Swift y sin dependencias externas.

## ⚡ Cómo funciona

1. ☀️ **Pide el modo HDR** — crea una ventanita de 1×1 píxel con Metal (`CAMetalLayer` en formato `rgba16Float` con `wantsExtendedDynamicRangeContent`) escondida en la esquina redondeada de la pantalla. Eso pide a macOS entrar en modo HDR XDR y libera el margen de brillo de la pantalla.
2. 🎚️ **Sube la luz** — cuando el margen HDR aparece (en tu M1 Pro llega a ×4.0), multiplica la tabla gamma de la pantalla con `CGSetDisplayTransferByTable` (256 muestras) por el factor elegido. Lo que pasa de 1.0 se dibuja dentro de ese margen extra.
3. ↩️ **Restaura** — al desactivar o salir, vuelve a escribir la tabla gamma original (solo si sigue siendo la suya).

No usa símbolos privados ni cambia el brillo normal: las teclas de brillo del Mac siguen funcionando igual. 🎛️

## 📥 Descarga e instalación

1. ⬇️ Ve a **[Releases](https://github.com/ivorsuarez/LumiMax/releases/latest)** y descarga `LumiMax-1.0.0-macOS-arm64.zip` (1,5 MB).
2. 📂 Descomprime el ZIP y arrastra **LumiMax.app** a la carpeta **Aplicaciones**.
3. ☀️ Ábrela: verás un sol en la barra de menús (no aparece nada en el Dock).
4. ▶️ Pulsa **Activar brillo extra** o pulsa `⌘⌥B`.

> 🛡️ La app está firmada de forma local (ad-hoc), no notarizada por Apple. Si macOS la bloquea la primera vez: clic derecho sobre LumiMax.app → **Abrir**, o ejecuta:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/LumiMax.app
> ```

**Requisitos:** macOS 14 o posterior, Apple Silicon (arm64) y una pantalla HDR XDR (MacBook Pro M1 Pro/Max o posterior, Pro Display XDR). En otras pantallas el resto de funciones siguen disponibles, pero el brillo extra no aparece. ℹ️

## 🎮 Uso

- Haz clic en el **sol ☀️** de la barra de menús para abrir el panel.
- **Botón grande** o **`⌘⌥B`** para activar o desactivar.
- **Deslizador “Brillo extra”** para elegir cuánta luz extra quieres (el panel muestra el factor y una estimación en nits).
- **Ajustes** dentro del mismo panel: inicio automático, protección de batería con su umbral y apagado automático.
- **Salir** cierra la app y restaura el color de la pantalla.

## 🛠️ Compilar desde el código

Requisitos: macOS 14+ y Xcode / Command Line Tools.

```bash
git clone https://github.com/ivorsuarez/LumiMax.git
cd LumiMax
./scripts/build_app.sh          # crea dist/LumiMax.app
open dist/LumiMax.app
```

Opciones útiles:

```bash
# Autoprueba: activa el brillo 4 s, informa margen HDR y gamma, y lo apaga
./dist/LumiMax.app/Contents/MacOS/LumiMax --selftest

# Muestra el panel en una ventana normal (para capturas de README)
open -n dist/LumiMax.app --args --panel-preview

# Igual, pero con el brillo extra activado
open -n dist/LumiMax.app --args --panel-preview --active

# Regenerar el icono (1024 px PNG)
swift scripts/make_icon.swift Resources/icon-1024.png
```

## 📁 Estructura

```
LumiMax/
├── Package.swift
├── Sources/LumiMax/
│   ├── LumiMaxApp.swift      # entrada SwiftUI + MenuBarExtra
│   ├── BoostEngine.swift     # estado, batería, temporizador, atajo, ajustes
│   ├── EDROverlay.swift      # ventana 1×1 con Metal que activa el modo HDR
│   ├── GammaBooster.swift    # tabla gamma: aplicar y restaurar
│   ├── HotKey.swift          # atajo global con Carbon
│   └── PopoverView.swift     # interfaz del panel
├── Resources/                # Info.plist e iconos
├── docs/                     # capturas e icono para el README
├── scripts/
│   ├── build_app.sh
│   └── make_icon.swift
├── LICENSE
└── README.md
```

## 🧪 Probado en

- MacBook Pro 14" M1 Pro, pantalla Liquid Retina XDR (3456×2234), macOS 26.5.1.
- Autoprueba: margen HDR ×4.0; con nivel 60 %, gamma ×1.600; al desactivar, gamma de vuelta a 1.000. ✅
- Panel verificado en la barra de menús (normal y activado). ✅

## ⚠️ Límites y avisos

- 🖥️ Solo funciona en pantallas con HDR XDR. En monitores normales no hay brillo extra.
- 🎬 Mientras el brillo extra está activo, el vídeo HDR puede perder algo de brillo máximo, porque el ajuste de gamma se aplica a toda la pantalla.
- 📏 Los nits que muestra el panel (500 → 1000) son una estimación a partir del factor; no se midieron con fotómetro.
- 🔬 Usa comportamiento no documentado de macOS (aunque con APIs públicas). Una actualización del sistema podría cambiar cómo funciona.
- 🍎 Solo Apple Silicon (arm64) en esta versión.
- 🔁 Con “Invertir colores” activo, LumiMax pausa el brillo extra a propósito.

## 🙏 Créditos e inspiración

- Idea original y referencia: **[BrightIntosh](https://github.com/niklasr22/BrightIntosh)** de Niklas Rousset (GPL-3.0). LumiMax es una implementación independiente desde cero, escrita con APIs públicas de macOS y publicada bajo licencia MIT; no contiene código de BrightIntosh.
- Hecha con Swift, SwiftUI, Metal, CoreGraphics, Carbon, IOKit y ServiceManagement. 🧰
- Existe otra app de pago con el nombre **LumiMax**; esta es independiente y gratuita, sin relación con aquella.

## 📄 Licencia

[MIT](LICENSE) © 2026 LumiMax. Usa, copia, modifica y comparte libremente. ❤️

---

### 🇬🇧 English summary

**LumiMax** is a free, open-source (MIT) macOS menu bar app that unlocks the full XDR brightness of your MacBook Pro (M1 Pro or later), boosting the display from 500 to up to 1000 nits. It uses a 1×1 Metal EDR window to trigger HDR mode and scales the display gamma table. Features: brightness slider, global ⌘⌥B shortcut, battery protection, auto-off timer, launch at login, and automatic recovery after sleep. No accounts, ads, tracking or payments. Download the latest release for macOS 14+ on Apple Silicon. ☀️
