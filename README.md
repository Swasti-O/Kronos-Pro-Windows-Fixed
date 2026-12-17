# Kronos Pro for Windows

Transparent chronograph desktop clock and system telemetry widget for Windows 10/11.

## Features

* **6 Dial Profiles \& 4 Bezel Styles:** Original Kronos, Classic Vernier, Minimalist Dots, Swiss Railway, Radar Crosshair, Solid Arc.
* **Live Telemetry \& Tooltips:** CPU, RAM, Battery, Temp, Network, and Disk rings with hover tooltips.
* **Interactive Modes:** Clock, Pomodoro (hover-scroll + chime), Stopwatch (with laps), and inner-circle Calendar.
* **Native Controls:** Click-through lock (Ctrl+Alt+L), auto-start on boot, 6 presets, and JSON backup.

## Quick Start

Double-click Launch-Kronos-Pro.bat to launch.

## Shortcuts

* Ctrl + Alt + L: Toggle click-through lock
* Layout Mode + Wheel: Resize ring radius (Shift: spacing, Ctrl: sweep)
* Pomodoro / Calendar + Wheel: Adjust focus timer or browse months

## License

MIT License







\# ⏱️ Kronos Pro for Windows



\*\*Kronos Pro\*\* is a lightweight, transparent chronograph desktop clock and live system telemetry widget for \*\*Windows 10 \& Windows 11\*\*. Ported from the Linux KDE Plasma edition to a native Win32/WPF + WebView2 HTML5 Canvas host, it requires \*\*zero Node.js, Python, or third-party background installers\*\*.



\---



\## ✨ Key Features



\### 🕰️ Chronograph Clock \& Motion Physics

\* \*\*6 Distinct Dial Track Profiles:\*\*

&#x20; \* `Original Kronos` — Clean thin track with major/minor graduations and inner numerals.

&#x20; \* `Classic Vernier` — Dual concentric tracks with fine micro-graduations and outer numerals.

&#x20; \* `Minimalist Dots` — Pure radial dot orbit with no continuous arc lines.

&#x20; \* `Swiss Railway` — Bold outer bezel with thick rectangular baton indices.

&#x20; \* `Radar Crosshair` — Segmented tactical sweep with cardinal crosshairs.

&#x20; \* `Solid Arc` — Sleek, uninterrupted neon glass track.

\* \*\*4 Capsule Bezel Styles:\*\* `Double Chrono Bezel`, `Single Rim`, `Frameless Pill`, and `Solid Accent Fill`.

\* \*\*Tangent-Rotated Chronograph Pills:\*\* Large double-bezel clock pills (`HH`, `MM`, `SS`) and sleek telemetry pills automatically rotate tangent to their orbital angle (toggleable).

\* \*\*Sweep Physics:\*\* Toggle between \*\*Clockwise\*\* or \*\*Counter-Clockwise (`CCW`)\*\* sweep, \*\*Rotating Dial Ring\*\*, and \*\*Smooth 60fps\*\* vs. \*\*Mechanical Quartz 1-Second Step\*\* motion.



\### 📊 Live System Telemetry Rings \& Hover Tooltips

\* \*\*6 Real-Time Hardware Rings:\*\* `CPU Load`, `RAM Usage`, `Battery Level`, `CPU Core Temp`, `Network I/O`, and `Disk I/O`.

\* \*\*Interactive Sensor Hover Tooltips:\*\* Hover your cursor over any sensor capsule or arc to display a live, color-coded readout (`⚙ CPU LOAD • 24%`, `♨ CPU TEMP • 46°C`, `⇅ NETWORK I/O • 180 KB/s`, etc.).

\* \*\*Independent Telemetry Geometry:\*\* Customize sensor ring rotation angle (`0°–360°`), sweep direction, arc sweep, radius, spacing, and scale numbers independently from the clock rings.



\### 🍅 Interactive Modes (Clock, Pomodoro, Stopwatch \& Calendar)

\* \*\*Clock Mode:\*\* 12H/24H format, triple-ring (`HH/MM/SS`) or dual-ring (`MM/SS`) layout, and customizable center hub (`DEC 2026`, `17 DEC 2026`, `2026-12-17`, `17/12/2026`).

\* \*\*Pomodoro Focus Timer:\*\*

&#x20; \* \*\*Hover \& Scroll to Set:\*\* Hover over the \*\*Minutes\*\* or \*\*Seconds\*\* capsule while paused and scroll the mouse wheel to adjust duration (`Shift + Scroll` for 5-minute steps).

&#x20; \* \*\*Web Audio Harmonic Chime \& Auto-Break Cycle:\*\* Plays a synthesized 3-note chime at `00:00` and automatically cycles between \*\*Focus\*\* and \*\*5-Minute Break\*\* phases.

\* \*\*Precision Stopwatch:\*\* Smooth centisecond sweep with live \*\*Lap Split (`Lap`)\*\* tracking displayed inside the center hub.

\* \*\*Fitted Inner-Circle Monthly Calendar:\*\* Automatically scales to fit cleanly inside the innermost clock ring; hover over the calendar and scroll up/down to browse months.



\### 🎨 Customization, Presets \& Native Windows Integration

\* \*\*6 One-Click Theme Presets:\*\* `Default Kronos`, `Bugatti Orange`, `Cyberpunk Neon`, `Matrix Terminal`, `Minimal Monochrome`, and `Classic Swiss`.

\* \*\*Typography \& Glow Controls:\*\* Customize font family, capsule scale, active arc thickness, track opacity, and neon glow intensity.

\* \*\*Native Click-Through Lock (`Ctrl + Alt + L`):\*\* Passes all mouse clicks straight through the widget to desktop icons and windows underneath.

\* \*\*Auto-Start on Windows Boot:\*\* One-click startup toggle inside Settings.

\* \*\*JSON Profile Backup:\*\* Export and import your complete layout, color, and telemetry configuration as a `.json` file.



\---



\## 🚀 Quick Start



\### Requirements

\* \*\*Windows 10 (1809+) or Windows 11\*\* (Microsoft Edge WebView2 Runtime is pre-installed on Windows 11 and modern Windows 10 builds).



\### Launch

1\. Download or clone this repository.

2\. Double-click \*\*`Launch-Kronos-Pro.bat`\*\* (or run `src\\KronosDesktopWidget.ps1` with PowerShell).



\---



\## ⌨️ Controls, Shortcuts \& Gestures



| Action / Control | How to Trigger |

| :--- | :--- |

| \*\*Toggle Click-Through Lock\*\* | Click \*\*`🔒 Lock`\*\* in the bottom HUD or press \*\*`Ctrl + Alt + L`\*\* anywhere |

| \*\*Drag \& Reposition Ring Groups\*\* | Click \*\*`✥ Layout`\*\*, then drag \*\*Clock Rings\*\*, \*\*Sensors\*\*, or \*\*Center Date\*\* |

| \*\*Resize Ring Radius (`Layout` Mode)\*\* | Hover over a ring group and \*\*Scroll Mouse Wheel\*\* |

| \*\*Adjust Ring Spacing (`Layout` Mode)\*\* | Hold \*\*`Shift` + Scroll Mouse Wheel\*\* over a ring group |

| \*\*Adjust Arc Sweep Angle (`Layout` Mode)\*\* | Hold \*\*`Ctrl` + Scroll Mouse Wheel\*\* over a ring group |

| \*\*Quick-Set Pomodoro Time\*\* | Switch to \*\*Pomodoro\*\*, hover over \*\*Minutes\*\* or \*\*Seconds\*\* pill, and \*\*Scroll\*\* (`Shift + Scroll` for ±5m) |

| \*\*Browse Calendar Months\*\* | Switch to \*\*Calendar\*\*, hover over the center grid, and \*\*Scroll\*\* |

| \*\*Open Customization Drawer\*\* | Click \*\*`⚙ Settings`\*\* in the bottom HUD |



\---



\## 📁 Project Structure



```text

kronos-pro-windows/

├── Launch-Kronos-Pro.bat          # Silent single-click launcher

├── README.md                      # Documentation

├── .gitignore                     # Excludes local WebView2 cache \& logs

└── src/

&#x20;   ├── KronosDesktopWidget.ps1    # Native Win32/WPF transparent window host, hotkey \& telemetry bridge

&#x20;   └── index.html                 # HTML5 Canvas chronograph engine, interactive modes \& settings drawer

```



\---



\## 📄 License



This project is open-source and available under the \*\*MIT License\*\*.



