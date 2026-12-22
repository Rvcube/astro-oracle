# ASTRO_ORACLE

**English** | [Русский](README.ru.md)

**ASTRO_ORACLE** is a web application (Flutter web) for building and analyzing
astrological charts: natal charts, transits, synastry, progressions, directions
and solar returns — with an interactive "time" control and chart overlay modes.

![Home screen](docs/screens/home.png)

## Features

- **Natal chart**: planets, houses (Koch), aspects, zodiac band; tapping a
  planet / house / aspect opens a detail card.
- **Interactive clock**: tap any digit group (day / month / year / hours /
  minutes / seconds) to highlight it and reveal ▲▼ arrows; a swipe (touch
  screen) or the mouse wheel (desktop) changes only the selected unit — the
  chart is recomputed live.
- **Chart 2 and its role**: "From saved", "Transit", "Direction", "Progression",
  "Synastry", "Solar". View modes: solo, two wheels side by side (each with
  its own clock), or the second chart overlaid on the first (cross-aspects).
- **Chart screens**: Chart / Planets / Houses / Aspects / Transits; charts are
  saved in the browser's local storage; create a chart from date, time and
  place (coordinates from the built-in city database or manually).
- **Astronomy built in**: planet positions, the Moon (Brown's theory, with a
  Pluto table) and houses are computed by the bundled Dart package
  `astro_core` — no external services, no network requests.

![Two wheels with their own clocks](docs/screens/both.png)
![Second chart overlaid on the first](docs/screens/overlay.png)

![Mobile version](docs/screens/mobile.png)

## Install & run (for a third-party user)

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install)
(current stable; the project is built with Dart 3.x) and Python 3 for the
static server.

1. **Clone the repository:**
   ```bash
   git clone https://github.com/Rvcube/astro-oracle.git
   cd astro-oracle
   ```
2. **Install app dependencies:**
   ```bash
   cd app
   flutter pub get
   ```
3. **Build the web bundle.** The `--no-web-resources-cdn` flag matters: without
   it the build pulls resources from a CDN and fails when offline:
   ```bash
   flutter build web --no-web-resources-cdn
   ```
4. **Start a local server** (from the repository root; it serves the build with
   no-cache headers so the browser never shows a stale version):
   ```bash
   python3 tools/serve_web.py 8321
   ```
   Then open `http://localhost:8321` in your browser.

### Quick option (development mode)

```bash
cd app
flutter run -d chrome
```
Opens the app in a Chrome tab with hot reload.

### Tests

```bash
cd app
flutter test
```

## Project structure

| Path | Purpose |
|---|---|
| `app/` | Flutter application (UI, screens, chart-wheel widgets) |
| `astro_core/` | Astronomy core: planets, Moon, Pluto, houses, aspects |
| `tools/serve_web.py` | No-cache static server for the web build |
| `docs/screens/` | Screenshots |
| `PLAN.md` | Iteration changelog (Russian) |

## Notes

- Charts are stored locally in the browser (localStorage); nothing is sent to
  a server.
- Pluto is computed from a prepared table (no external ephemerides); the other
  bodies use the analytical Meeus/Brown theories.
- House system is Koch (the code has a hook for switching).