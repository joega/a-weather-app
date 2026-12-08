# A Weather App for Omarchy

This package contains the compiled weather app, its Qt Quick forecast window,
native desktop effects, icons, and an optional Omarchy bar widget. The forecast
window does not require Python or Quickshell; the bar widget uses Omarchy's
existing Quickshell.

Extract the archive into a directory you own, then launch `./a-weather-app`.
On first launch, search for a worldwide city (optionally filter by country code),
choose a five-digit US ZIP code in Settings or opt in to
approximate local detection. The app keeps cached forecasts when a provider is
unavailable and marks stale data. Settings and cache use
`$XDG_STATE_HOME/a-weather-app` or `~/.local/state/a-weather-app`.

City results show region and country; choose a result to save it. Saved cities
reopen offline. Alerts are provided by NWS only for verified US locations;
unsupported or unknown coverage is explicitly labeled and is not an all-clear.
Open-Meteo's free API is for non-commercial use; commercial use requires an
appropriate provider plan. Geocoding data is provided by GeoNames via Open-Meteo.

Reopening the launcher shows and focuses an existing forecast window, including
one hidden while notifications or desktop effects keep the app running.
The launcher also supports `--bar`, `--refresh-bar`, `--show-window`,
`--hide-window`, `--toggle-window`, `--stop-effects`, and `--quit`.
The optional bar widget calls the same launcher
and refreshes previously saved weather in the background after login; local
detection is used only if previously enabled in Settings. To update or remove
the package, stop any active desktop effects and quit the app before switching
the plugin or launcher link. Keep the previous package and a backup of saved
state until the new version is verified.

If a release is still being published, the app retries the release pin with
fresh metadata and checks again about every five minutes while running.
Updates require a verified repository pin and matching archive.

The widget defaults to a compact icon and temperature, with a plain `!` for
active alerts, colored like the app: yellow for Moderate, salmon for
Severe/Extreme, and blue for Minor/Unknown. The highest known severity determines
the color when several alerts are active. Older runtimes without severity data
use neutral blue until updated. Hover for severity and alert details. Right-click
and choose **View Home alerts** when the bar reports an alert. This opens Home’s
alert feed while keeping the forecast on the city you were viewing. `◷` marks stale weather, and `?` means
current alert status is unknown. To use full text, right-click and disable
**Compact bar display**, or run
`omarchy bar set a-weather-app.weather compact false --json` (`true` restores
compact mode). Explicit preferences are preserved. Older runtimes without
compact data retain the full label.

The managed installer, plugin launcher and updater automatically make safe,
user-owned legacy installation folders private (mode 0700). Unsafe ownership,
directories writable by other users, and symlinks are refused. Saved weather and settings are
preserved. This app update requires no reboot.
Startup migrates older location state into `saved-locations.json`, retaining the
original files unchanged for rollback. The manifest becomes authoritative; saved
forecast caches are bounded and loaded only for active cities. Open **Locations**
(or **Ctrl+L**) to switch between up to 20 saved places. **Home** opens at startup
and supplies the bar and background notifications. **Viewing** controls the
forecast window and Live desktop; browsing another city keeps Home unchanged.
When these differ, the forecast header names the Home used by the bar and
notifications. Use the sidebar's sliders icon to add, rename, reorder, remove,
or set a place as Home. Home stays first; choose another Home before removing it.

Saved-location alert badges show the highest unexpired severity: yellow for
Moderate, salmon for Severe/Extreme, and blue for Minor/Unknown. Hover for alert
status and severity. Cached alerts retain their freshness label in the tooltip;
unknown or unsupported coverage is not an all-clear. Full forecasts are retained
for up to four cities; compact summaries can remain available for other saved
places. Opening a city without a retained forecast needs a connection.

Daily forecast rows use short local dates (for example, **Mon 7th** in US English).
Day details show one full date, such as **Mon, Dec 7, 2026**. Dates, clocks and
numbers follow the selected app language and desktop locale; forecast times use
the viewed city's timezone. Saved summaries show a localized date and regional
clock format in each saved location's timezone.
When a newer forecast has significant changes, select the summary below the
forecast briefing to compare it with the previous forecast you viewed for that
city. The details include affected hours and retrieval times.
Keep a complete pre-update state backup for downgrades, especially to versions
without worldwide city support.

Desktop effects require a compatible Hyprland build and explicit activation in
Settings. If effects are unavailable after a compositor update, the forecast
window remains usable. Reduced motion disables precipitation and lightning.

The package does not install itself, change desktop configuration, or enable
autostart. See the repository's root README for privacy, notifications, manual
launcher setup, the separate Omarchy plugin installation, troubleshooting, and
source-build instructions.
