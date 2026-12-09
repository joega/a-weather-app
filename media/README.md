# Screenshot provenance

The README's current forecast, saved-location, daily forecast and day-detail
images use the Qt Quick frontend's normal sky shader. The
`renderDocumentationScreenshots` test in `native/qt/tests/frontend_test.cpp`
supplies deterministic sample data dated December 7, 2026. The forecast labels
its illustrative alert as sample data.

The capture uses US English, Fahrenheit, Boston as Viewing, and San Diego as
Home. San Diego, Boston and New York demonstrate Severe, Moderate and Minor
badges respectively. Forecast dates begin December 7, 2026.

Build the frontend test with the current Qt resources. Run the capture in a
Wayland session with hardware OpenGL support.

```sh
(cd native/qt && qmake6 tests/frontend-test.pro -o .frontend-test.mk && make -f .frontend-test.mk)
mkdir -p /tmp/weather-doc-captures
env -u QT_QUICK_BACKEND QT_QPA_PLATFORM=wayland QSG_RHI_BACKEND=opengl \
QT_QPA_PLATFORMTHEME=generic QT_QUICK_CONTROLS_STYLE=Basic QT_IM_MODULE=none \
WEATHER_QT_DOC_SCREENSHOT_PREFIX=/tmp/weather-doc-captures/current \
native/qt/frontend-test renderDocumentationScreenshots
```

Review each image before copying `current-forecast.png` to `preview.png`,
`current-locations.png` to `media/locations-current.png`, `current-dates.png` to
`media/daily-current.png`, and `current-day.png` to
`media/day-details-current.png`. The test requires the sky shader to be active
before saving each image. Font and Qt versions can affect rasterization. The
test supplies all forecast data locally.

The older city-specific forecast, radar and air-quality images contain live
provider data captured October 10, 2026. The Shanghai language-menu image was
captured October 12, 2026. Only the specialized radar, air-quality and language
views remain in the README, explicitly labeled as historical captures. Existing
animation demos also predate this refresh.
