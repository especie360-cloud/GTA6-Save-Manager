<p align="center">
  <img src="assets/vice-banner.jpg" alt="GTA VI Save Manager — Vice City Sunset" width="100%" style="border-radius:12px;" />
</p>

<h1 align="center">🌴 GTA VI · Save Manager</h1>

<p align="center">
  <strong>v1.0.0</strong> · Bilingual <strong>EN / ES</strong> · Unified campaign timeline for <strong>VODKA v0.7.7</strong> &amp; <strong>LARP More Better v0.6.3</strong> · In-game <strong>F2</strong> Smartphone Overlay + Xbox Controller
</p>

---

<p align="center">
  <img src="assets/preview-ui.png" alt="GTA VI Save Manager Main Interface" width="88%" />
</p>

## ✨ Features

- **Automatic 1-Save-Per-Mission Archiving:** watches your autosaves live and archives one clean snapshot per mission with **SHA-256** verification — zero duplicate clutter, zero corruption.
- **Safe Progressive Substitution:** load any earlier mission as your **Main Save** without deleting later progress. As you play forward, subsequent slots update step by step while replaced copies are safely archived in `seguridad\reemplazados`.
- **Locked Favorites (`📌`):** pin your favorite chapters so they can never be deleted or overwritten automatically (progressive saving automatically skips pinned slots).
- **Shared `VODKA ↔ LARP` Timeline:** progress through a mission on one port and pick up right where you left off on the other.
- **In-Game Overlay (`F2` or `LB + D-Pad ↓`):** toggles both a compact click-through **HUD** and a draggable **Vice City Smartphone** with full mouse, keyboard, and **Xbox controller** support (`D-Pad ↑/↓` select, `D-Pad ←/→` page, `RB` switch port, `A` load mission, `B` close).
- **100% Portable & Bilingual (`EN / ES`):** no external dependencies, auto-detects Windows language (switchable live), and includes an interactive offline guide (**`Guia-Save-Manager.html`**) via the **`?`** button.

<p align="center">
  <img src="assets/preview-phone.png" alt="Vice City Smartphone Overlay" height="460" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/preview-hud.png" alt="Corner HUD Overlay" width="330" />
</p>

---

## 🚀 Quick Start

1. Download **`GTA6-Save-Manager-v1.0.0.zip`** from **[Releases](../../releases/latest)**.
2. Extract it anywhere (ideally next to your `VODKA` and/or `LARP` folders for automatic detection).
3. Run **`Abrir-Save-Manager.cmd`** (if your port lives on another path or drive, add it via the **`+`** button).
4. *(Optional)* Run **`Crear-Acceso-Directo.cmd`** to create a Desktop shortcut with the Vice City palm icon.
5. Click **`?`** inside the app or open **`Guia-Save-Manager.html`** for the full interactive manual (English & Spanish).

> **Recommendation:** Starting a fresh playthrough via **New game** is recommended so your timeline builds cleanly from `#001 Prologue` onward. Already mid-campaign on VODKA or LARP? Save Manager automatically detects the mission where you left off and appends every new mission from that point forward.

---

## 🎮 In-Game Overlay Controls

| Action | Keyboard / Mouse | Xbox Controller |
| :--- | :--- | :--- |
| Toggle HUD + Smartphone | `F2` | `LB` + `D-Pad ↓` |
| Move smartphone position | Drag top bar with Mouse | — |
| Select mission | `↑` / `↓` or click | `D-Pad ↑` / `D-Pad ↓` |
| Turn page (6 per view) | `←` / `→` | `D-Pad ←` / `D-Pad →` |
| Switch target port (`VODKA ↔ LARP`) | `Tab` or click `⇄ Port` | `RB` |
| Load mission & launch port | `Enter` or `▶ Load mission` | `A` |
| Close overlay | `F2` / `Esc` | `B` |

*(Verified zero conflict with WorldSmith, which uses `RB + D-Pad ←`.)*

---

## 📦 Compatibility

- **VODKA v0.7.7**
- **LARP More Better v0.6.3**
- **Windows 10 / Windows 11** (native PowerShell 5.1, zero external installs required; run the game in **Borderless Windowed** mode for overlays).
