# Screenshot provenance

The README's current forecast, saved-location, daily forecast and day-detail
images were rendered from the actual Qt Quick frontend on December 7, 2026,
using deterministic sample data in `renderDocumentationScreenshots` in
`native/qt/tests/frontend_test.cpp`. They demonstrate UI behavior, not current
weather. All alerts are illustrative; the forecast alert explicitly identifies
itself as sample data. No personal saved locations or settings are used.

The capture uses US English, Fahrenheit, Boston as Viewing, and San Diego as
Home. San Diego, Boston and New York demonstrate Severe, Moderate and Minor
badges respectively. Forecast dates begin December 7, 2026.

After building the frontend test with the current Qt resources, reproduce with:

```sh
(cd native/qt && qmake6 tests/frontend-test.pro -o .frontend-test.mk && make -f .frontend-test.mk)
mkdir -p /tmp/weather-doc-captures
QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=generic \
QT_QUICK_CONTROLS_STYLE=Basic QT_IM_MODULE=none QT_QUICK_BACKEND=software \
WEATHER_QT_DOC_SCREENSHOT_PREFIX=/tmp/weather-doc-captures/current \
native/qt/frontend-test renderDocumentationScreenshots
```

Review each image before copying `current-forecast.png` to `preview.png`,
`current-locations.png` to `media/locations-current.png`, `current-dates.png` to
`media/daily-current.png`, and `current-day.png` to
`media/day-details-current.png`. Font and Qt versions can affect rasterization.
The capture does not contact weather providers or change the installed app.

The older city-specific forecast, radar and air-quality images contain live
provider data captured October 10, 2026. The Shanghai language-menu image was
captured October 12, 2026. Only the specialized radar, air-quality and language
views remain in the README, explicitly labeled as historical captures. Existing
animation demos also predate this refresh.
