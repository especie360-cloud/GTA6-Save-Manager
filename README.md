<p align="center">
  <img src="assets/vice-banner.jpg" alt="GTA VI Save Manager — Vice City Sunset" width="100%" style="border-radius:12px;" />
</p>

<h1 align="center">🌴 GTA VI · Save Manager</h1>

<p align="center">
  <strong>v1.0.2</strong> · Bilingual <strong>EN / ES</strong> · Unified campaign timeline for <strong>VODKA v0.7.7</strong> &amp; <strong>LARP More Better v0.6.3</strong> · In-game <strong>F2</strong> Smartphone Overlay + Xbox Controller
</p>

---

<p align="center">
  <img src="assets/preview-ui.png" alt="GTA VI Save Manager Main Interface" width="88%" />
</p>

## 📖 How the Mission Timeline Works

Normally, GTA VI overwrites a single autosave slot so you cannot go back and replay earlier chapters. **GTA VI Save Manager** solves this by turning your playthrough into an organized, replayable mission timeline:

### 1. Every mission you unlock is automatically listed
As you play, the manager watches your game's save folder in real time and **automatically unfolds each new mission you unlock** into your list (`#001`, `#002`, `#003`, ...) — keeping **1 clean save per mission** (extra checkpoints inside the same mission refresh that slot instead of creating duplicates), verified with **SHA-256** checksums.

### 2. Replay any mission whenever you want
You can click any mission in your timeline (from the desktop window or directly inside the game using the **`F2` Smartphone Overlay**) to set it as your **Main Save (`★ Active`)** and replay it immediately.

### 3. Continuing forward from an earlier mission (Progressive Substitution)
Choosing an earlier mission **never wipes your later saves**:
- **Example:** Suppose you have **10 missions** (`#001` through `#010`) and you select **`#005`** as your Main Save to replay it.
- Missions **`#006` through `#010` stay completely intact**.
- If you keep playing forward from `#005` and unlock/reach the next mission ahead, your new progress will **progressively replace `#006`**, then `#007` if you keep going, and so on.
- Every replaced save is **automatically backed up** into `seguridad\reemplazados` before updating, so nothing is ever lost.
- Want to make sure a specific chapter is **never** overwritten? Click **`📌 Lock`** — progressive saving will automatically **skip over locked slots** and write to the next unlocked number.

### 4. Starting from scratch vs. using an existing save
- **🌱 Starting from a fresh save *(Recommended)*:** Click **New game** to start clean from `#001 Prologue`. That way your timeline builds every single mission in order from the very beginning of the campaign.
- **📥 Using an existing save (VODKA or LARP):** If you already have progress (for example, 30% or 50% into the story), Save Manager automatically detects the mission where you left off and registers it as your starting point. Every **new mission** you unlock from there will be added sequentially forward (`#002`, `#003`, ...) starting from your current progress.

### 5. One shared timeline across `VODKA ↔ LARP`
Both **VODKA v0.7.7** and **LARP More Better v0.6.3** share the exact same mission history. Finish a mission in LARP, switch to VODKA (from the app or right inside the `F2` overlay with `RB` / `Tab`), and continue right where you left off.

---

## ✨ Key Features

- **Automatic 1-Save-Per-Mission Archiving** with cryptographic **SHA-256** verification.
- **Safe Progressive Substitution** with automatic backups in `seguridad\reemplazados`.
- **Locked Favorite Missions (`📌`):** protects chapters from deletion and automatic overwrite.
- **Unified `VODKA ↔ LARP` Timeline:** switch ports seamlessly without losing progress.
- **In-Game Overlay (`F2` or `LB + D-Pad ↓`):** toggles both a compact click-through **HUD** and a draggable **Vice City Smartphone** with mouse, keyboard, and **Xbox controller** support.
- **100% Portable & Bilingual (`EN / ES`):** no external dependencies, auto-detects Windows language (switchable live — including save types, automatic notes, and known mission titles), and includes an interactive offline guide (**`Guia-Save-Manager.html`**) via the **`?`** button.

<p align="center">
  <img src="assets/preview-phone.png" alt="Vice City Smartphone Overlay" height="460" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/preview-hud.png" alt="Corner HUD Overlay" width="330" />
</p>

---

## 🚀 Quick Start

1. Download **`GTA6-Save-Manager-v1.0.2.zip`** from **[Releases](../../releases/latest)**.
2. Extract it anywhere (ideally next to your `VODKA` and/or `LARP` folders for automatic detection).
3. Run **`Abrir-Save-Manager.cmd`** (if your port lives on another path or drive, add it via the **`+`** button).
4. *(Optional)* Run **`Crear-Acceso-Directo.cmd`** to create a Desktop shortcut with the Vice City palm icon.
5. Click **`?`** inside the app or open **`Guia-Save-Manager.html`** for the full interactive manual (English & Spanish) including an interactive campaign timeline simulator.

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
