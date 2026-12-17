<p align="center">
  <img src="assets/vice-banner.jpg" alt="GTA VI Save Manager — Vice City Sunset" width="100%" style="border-radius:12px;" />
</p>

<h1 align="center">🌴 GTA VI · Gestor de Partidas / Save Manager</h1>

<p align="center">
  <strong>v1.0.0</strong> · Bilingüe <strong>ES / EN</strong> · Historial unificado para <strong>VODKA v0.7.7</strong> &amp; <strong>LARP More Better v0.6.3</strong> · Overlay móvil <strong>F2</strong> + Control de Xbox
</p>

---

<p align="center">
  <img src="assets/preview-ui.png" alt="Interfaz principal del Gestor de Partidas" width="88%" />
</p>

## ✨ ¿Qué hace? / What does it do?

- **1 guardado limpio por misión (automático):** vigila tus autoguardados en vivo y archiva cada capítulo nuevo sin duplicados ni corrupción (verificación criptográfica **SHA-256**).
- **Sustitución progresiva segura:** selecciona cualquier misión anterior como **Partida Principal** sin borrar las posteriores; al avanzar se actualizan paso a paso guardando copias previas en `seguridad\reemplazados`.
- **Misiones protegidas (`📌`):** bloquea tus capítulos favoritos para que nadie pueda borrarlos ni sobrescribirlos automáticamente.
- **Historial compartido `VODKA ↔ LARP`:** avanza en un port y continúa exactamente en el mismo punto en el otro.
- **Overlay dentro del juego (`F2` o `LB + Pad ↓`):** abre a la vez el **HUD discreto** y el **Celular Vice City** arrastrable, con soporte completo de mouse, teclado y **control de Xbox** (`Pad ↑/↓`, `Pad ←/→`, `RB` para cambiar de port, `A` para cargar, `B` para cerrar).
- **100% portable y bilingüe (`ES / EN`):** sin instalaciones externas, incluye guía interactiva interna (**`Guia-Save-Manager.html`**) accesible desde el botón **`?`** del Gestor.

<p align="center">
  <img src="assets/preview-phone.png" alt="Overlay Smartphone Vice City" height="460" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/preview-hud.png" alt="HUD Overlay" width="330" />
</p>

---

## 🚀 Instalación rápida / Quick Start

1. Descarga el archivo **`GTA6-Save-Manager-v1.0.0.zip`** desde la sección **[Releases](../../releases/latest)**.
2. Descomprímelo en una carpeta (idealmente junto a tus carpetas de `VODKA` y/o `LARP` para detección automática).
3. Ejecuta **`Abrir-Save-Manager.cmd`** (si tu port está en otra ruta, agrégalo con el botón **`+`**).
4. *(Opcional)* Ejecuta **`Crear-Acceso-Directo.cmd`** para crear un acceso directo en tu Escritorio con el ícono Vice City.
5. Pulsa **`?`** dentro del Gestor o abre **`Guia-Save-Manager.html`** para ver el manual completo interactivo en Español / Inglés.

> **Recomendación / Tip:** Para tener la línea completa desde `#001 Prólogo`, se recomienda iniciar una partida desde cero con **Partida nueva**. Si ya llevas avance en VODKA o LARP, el Gestor detectará automáticamente la misión donde te quedaste e irá sumando las nuevas a partir de ahí.

---

## 🎮 Controles del Overlay / Overlay Controls

| Acción / Action | Teclado / Mouse | Control Xbox |
| :--- | :--- | :--- |
| Abrir / cerrar HUD + Celular | `F2` | `LB` + `Pad ↓` |
| Seleccionar misión | `↑` / `↓` o clic | `Pad ↑` / `Pad ↓` |
| Cambiar de página (6 por vista) | `←` / `→` | `Pad ←` / `Pad →` |
| Cambiar port destino (`VODKA ↔ LARP`) | `Tab` o clic en `⇄ Port` | `RB` |
| Cargar misión y relanzar | `Enter` o `▶ Cargar misión` | `A` |
| Cerrar overlay | `F2` / `Esc` | `B` |

*(Sin conflictos con WorldSmith, que usa `RB + Pad ←`.)*

---

## 📦 Ports compatibles / Supported Ports

- **VODKA v0.7.7**
- **LARP More Better v0.6.3**
- Compatible con Windows 10 y Windows 11 (PowerShell 5.1 nativo, sin dependencias).
