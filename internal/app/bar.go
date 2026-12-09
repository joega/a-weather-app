package app

import (
	"fmt"
	"math"
	"strings"
	"time"

	"github.com/joega/a-weather-app/internal/locale"
	"github.com/joega/a-weather-app/internal/safeio"
	"github.com/joega/a-weather-app/internal/weather"
)

var friendlyConditions = map[string]string{"clear": "Clear", "partly_cloudy": "Partly cloudy", "cloudy": "Cloudy", "fog": "Fog", "drizzle": "Drizzle", "rain": "Rain", "snow": "Snow", "sleet": "Sleet", "thunderstorm": "Thunderstorm", "unknown": "Unavailable"}

func plainText(v any, n int) string { p, _ := weather.Plain(v, n, false); return stringOf(p) }

// Bar reads saved observations only and never initializes the app or any worker.
func Bar(state *safeio.Directory, now time.Time) M {
	language := locale.System()
	if state != nil {
		if controls, err := readControls(state, nil); err == nil && controls["language"] != "auto" {
			language = stringOf(controls["language"])
		}
	}
	tr := func(source string) string { return locale.T(language, source) }
	r := M{"schema_version": 1.0, "language": language, "label": "--° · " + tr("Unavailable"), "tooltip": tr("Weather and alerts unavailable"), "freshness": "unavailable"}
	compact := M{"temperature": "--°", "condition": "unknown", "is_day": true, "alert_count": nil, "alert_severity": nil}
	r["compact"] = compact
	if state == nil {
		return r
	}
	if now.IsZero() {
		now = time.Now()
	}
	location, forecast, profile, mode, _, e := readSaved(state)
	country, _ := profileIdentity(profile, mode)
	if location != nil {
		locationLimit := 244
		if compact["alert_severity"] != nil {
			// Preserve the severity even for an exceptionally long saved name.
			locationLimit = 96
		}
		r["tooltip"] = plainText(plainText(location["name"], locationLimit)+" · "+tr("Weather and alerts unavailable"), 256)
		if country != nil && country != "US" {
			locationLimit := 244
			if compact["alert_severity"] != nil {
				// Preserve the severity even for an exceptionally long saved name.
				locationLimit = 96
			}
			r["tooltip"] = plainText(plainText(location["name"], locationLimit)+" · "+tr("Weather unavailable")+" · "+tr("Alerts not supported here"), 256)
		}
	}
	if e != nil || forecast == nil {
		return r
	}
	controls, e := readControls(state, country)
	if e != nil {
		return r
	}
	// The bar owns this decoded forecast and only reads current conditions and
	// filtered alerts. The hourly and daily rows need no separate copy.
	selected := weather.SelectView(forecast, now, "live", nil, "subtle", false, false)
	fresh := stringOf(selected["freshness"])
	r["freshness"] = fresh
	if fresh != "fresh" && fresh != "stale" {
		return r
	}
	current, e := weather.WeatherRecord(object(forecast["current"]))
	if e != nil {
		return r
	}
	degrees := "--"
	if t, ok := current["temperature_c"].(float64); ok {
		if controls["units"] == "F" {
			t = t*9/5 + 32
		}
		// Match Forecast.temp's JavaScript Math.round, including negative ties.
		degrees = fmt.Sprintf("%.0f", math.Floor(t+0.5))
	}
	condition := tr(friendlyConditions[stringOf(current["condition"])])
	compact["temperature"] = degrees + "°"
	compact["condition"] = current["condition"]
	compact["is_day"] = current["is_day"] != false
	label := degrees + "° · " + condition
	if fresh == "stale" {
		label += " · " + tr("Stale")
	}
	alerts := object(object(selected["forecast"])["alerts"])
	items, _ := alerts["items"].([]any)
	alertText := tr("Alerts unavailable")
	if country != nil && country != "US" {
		alertText = tr("Alerts not supported here")
	}
	if country == "US" && alerts["status"] == "available" {
		compact["alert_count"] = len(items)
		if len(items) > 0 {
			compact["alert_severity"] = highestAlertSeverity(items)
			label += " · " + locale.N(language, "%n alert(s)", len(items))
		}
		events := []string{}
		for _, v := range items {
			event := plainText(object(v)["event"], 80)
			if event == "" {
				event = tr("Weather alert")
			}
			events = append(events, event)
			if len(events) == 2 {
				break
			}
		}
		alertText = strings.Join(events, "; ")
		if alertText == "" {
			alertText = tr("No active alerts in cached feed")
		}
	}
	if country == "US" && alerts["freshness"] == "pending" {
		alertText = tr("Checking official alerts")
	} else if country == "US" && alerts["freshness"] == "stale" {
		alertText = tr("Cached alert feed; current status unavailable")
	}
	if severity, ok := compact["alert_severity"].(string); ok {
		alertText = strings.Replace(tr("Severity: %1"), "%1", tr(severity), 1) + " · " + alertText
	}
	r["label"] = plainText(label, 96)
	if fresh == "stale" {
		condition += " · " + tr("Stale")
	}
	locationLimit := 244
	if compact["alert_severity"] != nil {
		// Preserve the severity even for an exceptionally long saved name.
		locationLimit = 96
	}
	r["tooltip"] = plainText(plainText(location["name"], locationLimit)+" · "+condition+" · "+alertText, 256)
	return r
}
