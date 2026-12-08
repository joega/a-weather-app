package app

import (
	"time"

	"github.com/joega/a-weather-app/internal/weather"
)

// homeAlertsEvent reads the current Home feed without changing the forecast
// selection or producing a new provider request.
func (a *App) homeAlertsEvent() M {
	a.mu.Lock()
	defer a.mu.Unlock()
	p := a.primary
	name := stringOf(p.location["name"])
	if a.saved != nil {
		if label := stringOf(savedEntry(a.saved.doc, p.id)["label"]); label != "" {
			name = label
		}
	}
	zone, err := time.LoadLocation(stringOf(p.location["timezone"]))
	if err != nil {
		zone = time.UTC
	}
	feed := p.alerts
	if feed == nil {
		feed = object(p.forecast["alerts"])
	}
	alerts := alertPresentation(weather.SelectAlerts(feed, a.options.Now()), p.country, zone)
	return M{"version": 1.0, "event": "show_home_alerts", "place": name, "timezone": zone.String(), "alerts": alerts}
}
