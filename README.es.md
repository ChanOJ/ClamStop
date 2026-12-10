<p align="center">
  <img src="https://sleepsteward.mach73.eu/img/icon-256.png" width="128" height="128" alt="">
</p>

<h1 align="center">Sleep Steward</h1>

<!-- Translation of README.md: keep it in step with it. Lead: the app's About tagline; summary: docs/brand.md (section 5b). -->
<p align="center">
  <a href="README.md">English</a> |
  <a href="README.de.md">Deutsch</a> |
  <a href="README.es.md">Español</a> |
  <a href="README.fr.md">Français</a> |
  <a href="README.ja.md">日本語</a> |
  <a href="README.zh-Hans.md">简体中文</a>
</p>

Ajusta con precisión cómo entra en reposo tu MacBook al cerrar la tapa, conectar una pantalla
externa o dejar tareas largas en marcha.

Tu Mac sigue activo mientras trabajan agentes de IA, apps o comandos, o durante el tiempo que
elijas, y luego puede entrar en reposo cuando terminan. Cerrar la tapa puede ponerlo en reposo,
incluso con una pantalla externa, y un Mac en reposo puede hibernar para ahorrar batería. Las
reglas y las protecciones (temperatura, adaptador de corriente, batería) se encargan del resto.

Una sola app para lo que normalmente requiere varias. Gratis, con todas sus funciones, y seguirá
siendo gratis.

Requiere macOS 14 Sonoma o posterior (chip de Apple o Intel).

Sitio web: <https://sleepsteward.mach73.eu/es/>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://sleepsteward.mach73.eu/img/menu-settings-es-dark.png">
  <img src="https://sleepsteward.mach73.eu/img/menu-settings-es-light.png" width="440"
       alt="El menú de Sleep Steward bajo la barra de menús y, después, su ventana de ajustes. El menú muestra qué mantiene activo el Mac, como Claude Code, y luego Mantener activo, Reposo ahora e Hibernar ahora. Los ajustes, pestaña General: al cerrar la tapa el Mac entra en reposo incluso con una pantalla conectada y, tras 1 hora, hiberna.">
</picture>
</p>

<p align="center">
  <a href="#instalación">Instalación</a> · <a href="docs/user-guide.md">Guía de uso (en inglés)</a> ·
  <a href="#preguntas-y-respuestas">Preguntas y respuestas</a> ·
  <a href="#votar-funciones">Votar funciones</a> ·
  <a href="#licencia">Licencia</a>
</p>

## Instalación

> **Descargas oficiales**: solo las [versiones de este repositorio](https://github.com/ChanOJ/SleepSteward/releases)
> y el [tap de Sleep Steward](https://github.com/ChanOJ/homebrew-tap) para Homebrew. Ambos están
> firmados y notarizados.

### Homebrew

Homebrew solo carga un cask de un tap distinto del suyo una vez que confías en él:

```bash
brew trust --cask chanoj/tap/sleep-steward
```

```bash
brew install --cask chanoj/tap/sleep-steward
```

### Descarga

1. Descarga `SleepSteward-<version>.dmg` de la
   [última versión](https://github.com/ChanOJ/SleepSteward/releases/latest).
2. Opcional: descarga el archivo `.sha256` que lo acompaña y comprueba la descarga:

   ```bash
   cd ~/Downloads && shasum -a 256 -c SleepSteward-*.dmg.sha256
   ```

3. Abre el DMG y arrastra **Sleep Steward** a **Applications**. Expulsa el DMG.

Para compilarlo por tu cuenta, consulta [Build from source](docs/building.md) (en inglés).

### Primera apertura

1. Abre Sleep Steward desde la carpeta Aplicaciones. Las versiones están firmadas y notarizadas,
   así que macOS las abre con normalidad; para una compilación propia, consulta
   [Opening an unsigned build](docs/building.md#opening-an-unsigned-build) (en inglés).
2. [Permite el servicio en segundo plano](#permitir-el-servicio-en-segundo-plano).
3. Activa **Abrir al iniciar sesión** (pestaña **App**): Sleep Steward solo funciona mientras la
   app está abierta.

### Permitir el servicio en segundo plano

Hacer hibernar el Mac requiere permisos de administración, así que Sleep Steward instala un
pequeño servicio en segundo plano, que macOS te pide aprobar.

1. En la primera apertura, Sleep Steward registra el servicio. La ventana de ajustes muestra
   "Esperando aprobación en Ajustes del Sistema".
2. Haz clic en **Abrir Ajustes del Sistema…**, o abre **Ajustes del Sistema > General > Ítems de
   inicio y extensiones** (**Ítems de inicio** en macOS 14).
3. En **Actividad de apps en segundo plano** (**Permitir en segundo plano** en versiones
   anteriores de macOS), activa el interruptor de **Sleep Steward**, para que se ponga azul, y
   autentícate con una cuenta de administración:

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="docs/images/allow-background-service-dark.png">
     <img src="docs/images/allow-background-service-light.png" width="444"
          alt="El interruptor de Sleep Steward que hay que activar en Ajustes del Sistema">
   </picture>

4. macOS puede cerrar Sleep Steward en ese momento: vuelve a abrirlo desde la carpeta
   Aplicaciones. El estado se actualiza en unos segundos.

## Funciones

- **Tapa e hibernación**: reposo al cerrar la tapa, incluso con una pantalla externa, y luego
  hibernación tras un tiempo, con ajustes distintos cuando funciona con batería.
- **Mantener activo**: desde la barra de menús, durante un tiempo, hasta una hora o hasta que lo
  desactives.
- **Agentes de IA**: mantener activo el Mac mientras trabajan Claude Code, Codex, Gemini CLI,
  Cursor y otros agentes, mediante sus hooks.
- **Apps en actividad**: mantener activo el Mac mientras trabajan las apps o los comandos que
  elijas.
- **Reglas**: decidir según el adaptador de corriente, la pantalla y la hora.
- **Protecciones**: vigilan la temperatura, el adaptador de corriente, el tiempo y la batería
  mientras la tapa está cerrada.
- **Diagnóstico**: un registro de reposo, un informe de reposo, qué mantiene activo el Mac, una
  comprobación del estado.

Cada ajuste se describe en la [guía de uso](docs/user-guide.md) (en inglés), junto con la
[línea de comandos](docs/user-guide.md#command-line) y cómo
[desinstalarlo](docs/user-guide.md#uninstall). Organización del código:
[docs/architecture.md](docs/architecture.md); para contribuir, consulta
[CONTRIBUTING.md](CONTRIBUTING.md) (en inglés).

## Preguntas y respuestas

### ¿Por qué mi MacBook no entra en reposo al cerrar la tapa con un monitor externo?

Cuando un MacBook está conectado a la corriente y a una pantalla externa, macOS lo mantiene activo
al cerrar la tapa (modo clamshell). Ajustes del Sistema no ofrece ninguna opción para
desactivarlo. Sleep Steward puede poner el Mac en reposo en cuanto se cierra la tapa.

### ¿Cómo mantengo mi Mac activo con la tapa cerrada?

Elige **Mantener activo** en el menú de Sleep Steward durante el tiempo que necesites, añade una
regla para tu puesto de trabajo o pon **Al cerrar la tapa** en **Como macOS**. Las protecciones lo
detienen si el Mac se calienta mucho o si queda poca batería.

### ¿Por qué se descarga la batería de mi MacBook en reposo?

Un Mac en reposo mantiene la memoria alimentada y se reactiva de vez en cuando para la red y el
mantenimiento, así que la batería se agota en unos días. Al hibernar, la memoria se guarda en el
disco y el Mac deja de consumir energía. En un Mac con chip de Apple, los retardos de espera de
`pmset` no tienen efecto, así que Sleep Steward hace hibernar el Mac por sí mismo: tras el tiempo
que elijas, de 5 minutos a 4 horas de reposo, o al momento cuando queda poca batería.

### ¿Cómo mantengo mi Mac activo mientras trabaja Claude Code, Codex o Cursor?

Activa **Mantener activo mientras trabajan los agentes de IA** en los ajustes. Sleep Steward añade
hooks a los agentes y mantiene el Mac activo mientras alguno trabaja, incluso con la tapa cerrada,
y luego lo deja entrar en reposo cuando terminan. Hay hooks para Claude Code, Codex, Gemini CLI,
Antigravity, Cursor, GitHub Copilot CLI, Mistral Vibe y Kiro CLI.

### ¿Puedo usar `caffeinate` o `pmset` en su lugar?

Sí, ambos vienen con macOS: `caffeinate` mantiene el Mac activo mientras se ejecuta un comando, y
`pmset` cambia los ajustes de reposo de todo el sistema. Sleep Steward hace lo mismo desde la
barra de menús, se detiene por sí mismo cuando termina el trabajo, se ocupa de la tapa y de la
hibernación, y restablece los ajustes que cambió cuando lo desinstalas.

### ¿Funciona en MacBook Air, MacBook Pro y Mac de escritorio?

Sí, en cualquier Mac con chip de Apple o procesador Intel y macOS 14 Sonoma o posterior. Un Mac
mini, iMac, Mac Studio o Mac Pro no tiene tapa: mantenerlo activo funciona igual, y un Mac en
reposo hiberna tras el tiempo que elijas.

Más respuestas en las [preguntas frecuentes del sitio web](https://sleepsteward.mach73.eu/es/#faq).

## Votar funciones

Ayuda a elegir lo que viene: vota las funciones que usarías en
[Ideas](https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas?discussions_q=is%3Aopen+sort%3Atop)
con la flecha junto a cada una (se necesita una cuenta de GitHub). ¿Falta algo? Propón ahí una
idea nueva, en inglés. Los problemas y errores van a
[Issues](https://github.com/ChanOJ/SleepSteward/issues) (en inglés); los problemas de seguridad, a
un informe privado ([SECURITY.md](SECURITY.md)). La app enlaza a la misma página:
**Acerca de > Votar funciones**.

## Licencia

MIT, consulta [LICENSE](LICENSE).

La función que mantiene activo el Mac para los agentes de IA adapta ideas y reglas de
[clamshut](https://github.com/IshaanChamoli/clamshut) de Ishaan Chamoli (MIT), y las
actualizaciones usan [Sparkle](https://sparkle-project.org) (MIT): consulta
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
