# Kronos Pro for Windows

**Kronos Pro** is a lightweight, transparent chronograph desktop clock and live system telemetry widget for **Windows 10 & Windows 11**. Ported from the Linux KDE Plasma edition to a native Win32/WPF + WebView2 HTML5 Canvas host, it requires **zero Node.js, Python, or third-party background installers**.

---

## Key Features

### Beat-Reactive Pulse, World Clock 2nd Timezone, 52 Visualizers & Quick Profile Slots (v3.0.0)
- **Beat-Reactive Center Hub & Ring Pulse:** Toggleable sub-bass reactive glow and stroke pulse on the Center Hub hero digits and Clock Rings (**Settings -> Media -> Visualizer Ring FX**).
- **World Clock (2nd Timezone Indicator):** Display a secondary timezone readout (`UTC`, `NYC`, `LON`, `FRA`, `DXB`, `IST`, `SGP`, `TYO`, `SYD`, `SFO`) in the Center Hub alongside a matching diamond pip on the Hour ring (**Settings -> Clock & Hub**).
- **52 Radial Audio Visualizer Engines:** Added **DNA Chromatic Helix**, **Black Hole Accretion Disk**, **Seismic Richter Needle**, **Cyber Rain Matrix**, and **Harmonic Lissajous Scope** to `src/visualizers.js`.
- **Live Now-Playing Track Ticker & Per-Ring Controls:** Compact live track/artist ticker inside the Media Controls Pill (with toggle), click-any-sensor-ring to launch **Task Manager**, independent **Clock/Sensor Ring Opacity** sliders, and **5 Quick-Switch Profile Slots**.
### Modular Visualizer Engine, Smooth Multi-Stop Gradients & Shareable Preset Codes (v2.8.0)
- **Modular `src/visualizers.js` Architecture:** Extracted all 47 radial audio visualizer engines into a dedicated `window.KronosVisualizers` module with full in-app auto-updater support and removed legacy files.
- **Smooth 3-Stop Gradient Interpolation:** Added a **Smooth 3-Stop Gradient** toggle in the Visualizer Color drawer so custom 3-color palettes and themes blend smoothly across inner, mid, and outer stops.
- **1-Click Shareable Preset Codes (`KRONOS28:...`):** Copy or paste your entire clock, sensor, and visualizer configuration as a single compact text code right inside **Settings -> System -> Profile Backup & Sharing**.
- **Outer Visualizer Clipping & GDI Safety Fixes:** Widened the `SetWindowRgn` click-through boundary for wide particle visualizers (`Cosmic Dust`, `Milky Way`), fixed Center Hub hover media bar coordinates, and tightened Win32 GDI region handle cleanup.
### Modular Visualizer Engine, Smooth Multi-Stop Gradients & Shareable Preset Codes (v2.8.0)
- **Modular `src/visualizers.js` Architecture:** Extracted all 47 radial audio visualizer engines into a dedicated `window.KronosVisualizers` module with full in-app auto-updater support and removed legacy files.
- **Smooth 3-Stop Gradient Interpolation:** Added a **Smooth 3-Stop Gradient** toggle in the Visualizer Color drawer so custom 3-color palettes and themes blend smoothly across inner, mid, and outer stops.
- **1-Click Shareable Preset Codes (`KRONOS28:...`):** Copy or paste your entire clock, sensor, and visualizer configuration as a single compact text code right inside **Settings -> System -> Profile Backup & Sharing**.
- **Outer Visualizer Clipping & GDI Safety Fixes:** Widened the `SetWindowRgn` click-through boundary for wide particle visualizers (`Cosmic Dust`, `Milky Way`), fixed Center Hub hover media bar coordinates, and tightened Win32 GDI region handle cleanup.
### Particle & Cosmic Visualizer Engines, Onboarding Guide & Deep-Sleep Optimization (v2.7.0)
- **47 Radial Visualizer Styles:** Added **✨ Cosmic Dust & Implosion** (900-particle orbital dust cloud + deep center-implosion suction) plus 16 new cosmic, particle, halftone, ribbon-mesh, and nebula engines.
- **1-Click Starter Layouts & First-Launch Welcome Guide:** Added a dismissible quick-start onboarding card (`? Guide` in Settings), live **Layout Mode** shortcut banner, balanced out-of-the-box proportions, and 1-click **Samurai Split-Arc** & **Minimal Halo** starter layouts right at the top of the **Style** tab.
- **Individual Element Visibility Toggles & Deep-Sleep Resource Gating:** Independently show or hide **Clock Rings**, **Sensor Telemetry Rings**, **Center Hub**, **Audio Visualizer Ring**, **Media Controls Pill**, and **Animated Theme Aura FX**—automatically pausing background WASAPI audio and Win32 sensor polling when disabled.
- **2-Pass Neon Bloom GPU Optimization:** Replaced per-segment Gaussian `shadowBlur` with batched 2-pass neon bloom and single-pass particle batching, cutting active music GPU load by 55%–70% for smooth performance even on low-spec laptops.

### Pro Audio Visualizer Studio & Independent Ring Geometry (v2.6.0)
- **30 Radial Visualizer Styles:** Added 8 new engines (*Sonic Iris Aperture*, *Liquid Mercury Wave*, *Solar Corona Flares*, *Chrono Escapement Gears*, *Quantum Hex Lattice*, *Prism Spectrum Fan*, *Tactical Sonar Ping*, and *Plasma Torus Rings*) alongside **6 One-Click Visualizer Presets** (*Bass Cannon*, *Studio EQ*, *Ambient Mandala*, *Cyber Hyperdrive*, *Liquid Chill*, and *Tactical Radar*).
- **3-Channel Custom Manual Colors:** Pick independent **Primary / Base**, **Secondary / Peak**, and **Accent / Spark** hex colors directly in the Media drawer with full JSON profile backup/restore.
- **3-Band EQ Gain, Max Reach Ceilings & Peak Limit Curves:** Independently tune **Bass**, **Mid**, and **Treble** gains and hard reach limits (`20%–150%`), choose between **Linear**, **Punchy**, or **Soft Limiter** curves, switch **Symmetry Layouts** (`2x`, `4x`, `6x`, `360°`), and adjust **Reaction Smoothing** and **Spin Speed**.
- **Independent Visualizer Layout & Arc-Sweep Compliance:** Drag and scroll-resize the **Visualizer Ring** independently via **`✥ Layout ▾`**, set custom **Visualizer Arc Sweep (`40°–360°`)** and **Rotation Angle**, and enjoy strict arc-sweep clipping across all 26 dial tracks and 30 visualizer styles.

### Chronograph Clock & Motion Physics
* **6 Distinct Dial Track Profiles:**
  * `Original Kronos` — Clean thin track with major/minor graduations and inner numerals.
  * `Classic Vernier` — Dual concentric tracks with fine micro-graduations and outer numerals.
  * `Minimalist Dots` — Pure radial dot orbit with no continuous arc lines.
  * `Swiss Railway` — Bold outer bezel with thick rectangular baton indices.
  * `Radar Crosshair` — Segmented tactical sweep with cardinal crosshairs.
  * `Solid Arc` — Sleek, uninterrupted neon glass track.
* **4 Capsule Bezel Styles:** `Double Chrono Bezel`, `Single Rim`, `Frameless Pill`, and `Solid Accent Fill`.
* **Tangent-Rotated Chronograph Pills:** Large double-bezel clock pills (`HH`, `MM`, `SS`) and sleek telemetry pills automatically rotate tangent to their orbital angle (toggleable).
* **Sweep Physics:** Toggle between **Clockwise** or **Counter-Clockwise (`CCW`)** sweep, **Rotating Dial Ring**, and **Smooth 60fps** vs. **Mechanical Quartz 1-Second Step** motion.

### Live System Telemetry Rings & Hover Tooltips
* **6 Real-Time Hardware Rings:** `CPU Load`, `RAM Usage`, `Battery Level`, `CPU Core Temp`, `Network I/O`, and `Disk I/O`.
* **Interactive Sensor Hover Tooltips:** Hover your cursor over any sensor capsule or arc to display a live, color-coded readout (`CPU LOAD`, `CPU TEMP`, `NETWORK I/O`, etc.).
* **Independent Telemetry Geometry:** Customize sensor ring rotation angle (`0°–360°`), sweep direction, arc sweep, radius, spacing, and scale numbers independently from the clock rings.

### Interactive Modes (Clock, Pomodoro, Stopwatch & Calendar)
* **Clock Mode:** 12H/24H format, triple-ring (`HH/MM/SS`) or dual-ring (`MM/SS`) layout, and customizable center hub (`DEC 2026`, `17 DEC 2026`, `2026-12-17`, `17/12/2026`).
* **Pomodoro Focus Timer:**
  * **Hover & Scroll to Set:** Hover over the **Minutes** or **Seconds** capsule while paused and scroll the mouse wheel to adjust duration (`Shift + Scroll` for 5-minute steps).
  * **Web Audio Harmonic Chime & Auto-Break Cycle:** Plays a synthesized 3-note chime at `00:00` and automatically cycles between **Focus** and **5-Minute Break** phases.
* **Precision Stopwatch:** Smooth centisecond sweep with live **Lap Split (`Lap`)** tracking displayed inside the center hub.
* **Fitted Inner-Circle Monthly Calendar:** Automatically scales to fit cleanly inside the innermost clock ring; hover over the calendar and scroll up/down to browse months.

### Unified Layout Dropdown & Direct Manipulation (v2.4.0)
* **Dedicated `✥ Layout ▾` Selector:** Choose `Whole Widget`, `Time Ring`, `Sensors Ring`, or `Date & Hub` directly from the bottom dock. Selecting any move mode temporarily pauses click-through lock so you can position elements immediately, and choosing `✓ Done` saves your layout and restores your previous lock state.
* **Part-Aware Wheel Resizing & Spacing:** Scroll the mouse wheel while a Layout target is active to resize that exact element (or scale the entire widget proportionally), or hold `Shift + Scroll` to adjust ring spacing and inner text balance.

### Customization, Presets & Native Windows Integration
* **2-Category Theme Picker, 9 New Animated Aura Themes & 6 New Audio Visualizer Styles (v2.4.0):** Organized all 37 themes into **Animated Aura Themes (13)** and **Plain Signature Themes (24)** with instant filter pills, added **Prismatic Fiber Burst**, **Sapphire Warp Burst**, **Cyber Pulse Wave**, **Liquid Plasma Ripples**, **Astral Constellation Web**, **Sakura Rose Bokeh**, **Aurora Borealis Ribbons**, **Amethyst Stardust**, and **Solar Flare Embers**, added 6 new theme-matched visualizer styles (**Warp Speed Streaks**, **Constellation Laser Web**, **Diamond Flame Spires**, **Cyber Sawtooth Matrix**, **Orbital Plasma Comets**, **Kaleidoscope Lotus Petals**) with razor-sharp native glow, and added automatic 150% DPI taskbar clearance.
* **Toggleable Lite / Eco Mode & Zero-WMI Native Telemetry (v2.4.0):** Replaced periodic WMI queries with instant native Win32 telemetry (`GetSystemTimes` + `GlobalMemoryStatusEx`), added an 8-second startup cushion so Windows login never stalls on 8 GB RAM laptops, and added a toggleable **Lite / Eco Mode (30 FPS)** in **Settings -> System** that keeps all sparkles, bokeh, and cosmic silk ribbons active at a smooth, lightweight 30 FPS.
* **Seamless Multi-Monitor & Display-Switch Sync (v2.4.0):** Live DisplaySettingsChanged listener + DPI-accurate WorkingArea placement automatically adapts when switching **Win + P** (**Extend**, **Show only on 2**, **Show only on 1**, **Duplicate**), supports left-positioned negative-X monitors and mixed DPI scaling, and adds a live **Move to Monitor 1 / 2** switcher right in the System Tray menu.
* **7 New Luxury & Ambient Presets + 6 Custom Dial Tracks (v2.4.0):** Added **Bugatti Chiron Pur Sport**, **Celestial Observatory**, **Geneva Fluted Jubilee**, **F-22 Stealth HUD**, plus three animated ambient aura presets (**Teal Confetti Bokeh**, **Cosmic Silk Ribbons**, and **Champagne Gold Dust**) with live floating bokeh orbs, tumbling metallic confetti, gold crystal dust, and multi-filament silk wave curtains—while keeping your surrounding desktop 100% clickable.
* **Orbital Pulse Dial Profile & Leaner Host Script (v2.4.0):** Added the dynamic **Orbital Pulse** dial track (60 segmented radar ticks that illuminate and decay along a trailing wake as the second hand sweeps past) and deduplicated KronosDesktopWidget.ps1 for faster startup.
* **Custom Sensor Threshold Warning Glows (v2.4.0):** Configure custom warning thresholds and alert colors for **CPU / RAM Load**, **CPU Temperature**, and **Low Battery** under **System -> Sensor Rings** so arcs and badges glow automatically when thresholds are crossed, alongside **14 Dial Track Profiles** (Tachymeter Chrono, Orbital Segmented, Sonar Pulse) and the **Multi-Monitor Target Selector**.
* **Instant-Open Settings Drawer & Tab Organization (v2.4.0):** Frame-1 hit-zone synchronization eliminates drawer open slicing/lag, **Brand Logo & Tagline** is organized cleanly inside the **Style** tab, and **Drag & Scroll-Resize** lives under **Layout**.
* **6 One-Click Theme Presets:** `Default Kronos`, `Bugatti Orange`, `Cyberpunk Neon`, `Matrix Terminal`, `Minimal Monochrome`, and `Classic Swiss`.
* **Typography & Glow Controls:** Customize font family, capsule scale, active arc thickness, track opacity, and neon glow intensity.
* **Native Click-Through Lock (`Ctrl + Alt + L`):** Passes all mouse clicks straight through the widget to desktop icons and windows underneath.
* **Auto-Start on Windows Boot:** One-click startup toggle inside Settings.
* **JSON Profile Backup:** Export and import your complete layout, color, and telemetry configuration as a `.json` file.

---

## Quick Start

### Requirements
* **Windows 10 (1809+) or Windows 11** (Microsoft Edge WebView2 Runtime is pre-installed on Windows 11 and modern Windows 10 builds).

### Launch
1. Download or clone this repository.
2. Double-click **`Launch-Kronos-Pro.bat`** (or run `src\KronosDesktopWidget.ps1` with PowerShell).

---

## Controls, Shortcuts & Gestures

| Action / Control | How to Trigger |
| :--- | :--- |
| **Toggle Click-Through Lock** | Click **`Lock`** in the bottom HUD or press **`Ctrl + Alt + L`** anywhere |
| **Reposition Widget or Parts** | Open **`✥ Layout ▾`**, pick **`Whole Widget`**, **`Time Ring`**, **`Sensors Ring`**, or **`Date & Hub`**, and drag anywhere; select **`✓ Done`** when finished |
| **Resize Selected Layout Target** | Select a target in **`✥ Layout ▾`** and **Scroll Mouse Wheel** (`Whole Widget` scales all parts proportionally) |
| **Adjust Ring Spacing / Sub-Scale** | Select a target in **`✥ Layout ▾`** and hold **`Shift` + Scroll Mouse Wheel** (`clkSp` / `senSp` ring gap or Date sub-text balance) |
| **Quick-Set Pomodoro Time** | Switch to **Pomodoro**, hover over **Minutes** or **Seconds** pill, and **Scroll** (`Shift + Scroll` for ±5m) |
| **Browse Calendar Months** | Switch to **Calendar**, hover over the center grid, and **Scroll** |
| **Open Customization Drawer** | Click **`Settings`** in the bottom HUD |

---

## Project Structure

* `Launch-Kronos-Pro.bat` — Silent single-click launcher
* `README.md` — Documentation
* `.gitignore` — Excludes local WebView2 cache & logs
* `src/KronosDesktopWidget.ps1` — Native Win32/WPF transparent window host, hotkey & telemetry bridge
* src/index.html — HTML5 Canvas chronograph engine, interactive modes & settings drawer
* src/visualizers.js — Modular 47-style HTML5 Canvas audio visualizer renderer

---

## License

This project is open-source and available under the **MIT License**.



