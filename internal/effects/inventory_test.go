package effects

import "testing"

func TestSupportedPluginInventoryTransitions(t *testing.T) {
	bars := object{"name": "hyprbars", "author": "Vaxry", "version": "1.0", "handle": "abc"}
	weather := object{"name": weatherPluginName, "handle": "def"}
	for _, baseline := range [][]any{{}, {bars}} {
		if err := ValidatePluginBaseline(baseline); err != nil {
			t.Fatal(err)
		}
		loaded := append(append([]any{}, baseline...), weather)
		if !pluginLoadMatches(baseline, loaded) {
			t.Fatal("weather load did not preserve the foreign baseline", baseline, loaded)
		}
		for _, changed := range [][]any{baseline, {weather, weather}, {weather, bars, bars}, {weather, object{"name": "unknown"}}} {
			if pluginLoadMatches(baseline, changed) {
				t.Fatal("accepted missing, duplicated or unsupported plugin", changed)
			}
		}
	}
	replacedBars := clone(bars)
	replacedBars["handle"] = "new-handle"
	if pluginLoadMatches([]any{bars}, []any{replacedBars, weather}) {
		t.Fatal("replacement foreign plugin was mistaken for the captured baseline")
	}
	for _, baseline := range [][]any{{weather}, {bars, bars}, {object{"name": "other"}}, {nil}} {
		if ValidatePluginBaseline(baseline) == nil {
			t.Fatal("accepted an unsupported or ambiguous initial inventory", baseline)
		}
	}
}
