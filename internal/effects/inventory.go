package effects

import (
	"errors"
	"reflect"
)

const weatherPluginName = "a-weather-app-frame-alignment"

// ValidatePluginBaseline accepts only the titlebar plugin shipped by Omarchy
// alongside weather effects. Other plugins still require a compatibility review.
// The entire baseline, including its handles, must survive loading and unloading.
func ValidatePluginBaseline(inventory []any) error {
	if len(inventory) > 1 {
		return errors.New("unsupported compositor plugins")
	}
	for _, row := range inventory {
		plugin := obj(row)
		if plugin["name"] != "hyprbars" || plugin["author"] != "Vaxry" || plugin["version"] != "1.0" || text(plugin["handle"]) == "" {
			return errors.New("unsupported compositor plugin")
		}
	}
	return nil
}

// ownedPluginBaseline requires exactly one weather plugin and returns the
// supported foreign inventory in compositor order. It never authorizes an unload
// without a separate exact comparison to the captured loaded inventory.
func ownedPluginBaseline(inventory []any) ([]any, error) {
	if len(inventory) < 1 || len(inventory) > 2 {
		return nil, errors.New("weather plugin inventory size invalid")
	}
	baseline := make([]any, 0, len(inventory))
	owned := 0
	for _, row := range inventory {
		if obj(row)["name"] == weatherPluginName {
			owned++
		} else {
			baseline = append(baseline, row)
		}
	}
	if owned != 1 {
		return nil, errors.New("weather plugin ownership ambiguous")
	}
	return baseline, ValidatePluginBaseline(baseline)
}

func pluginLoadMatches(baseline, loaded []any) bool {
	foreign, err := ownedPluginBaseline(loaded)
	return err == nil && reflect.DeepEqual(foreign, baseline)
}
