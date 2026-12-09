package updater

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"
)

func TestWeatherBarRestoreLeavesExistingChoicesAlone(t *testing.T) {
	home := privateState(t)
	t.Setenv("HOME", home)
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(home, ".config"))
	install := LinuxInstallation{PluginRoot: DefaultPluginRoot()}
	path := install.omarchyBarConfigPath()
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		t.Fatal(err)
	}
	write := func(content []byte) {
		t.Helper()
		if err := os.WriteFile(path, content, 0600); err != nil {
			t.Fatal(err)
		}
	}
	offBar := []byte(`{"version":1,"bar":{"layout":{"right":["omarchy.audio"]}}}`)
	write(offBar)
	if placement := install.captureWeatherPlacement(); placement != nil {
		t.Fatal("widget was disabled before update", placement)
	}
	if changed, err := restoreWeatherPlacement(path, nil); err != nil || changed {
		t.Fatal("disabled widget was restored", changed, err)
	}
	write([]byte(`{"version":1,"bar":{"layout":{"right":["omarchy.audio","a-weather-app.weather"]}}}`))
	placement := install.captureWeatherPlacement()
	if placement == nil || placement.Section != "right" || placement.Index != 1 {
		t.Fatal("legacy string layout entry was not captured", placement)
	}
	for _, current := range [][]byte{
		[]byte(`{"version":1,"bar":{"layout":{"left":[{"id":"a-weather-app.weather","compact":true}],"right":["omarchy.audio"]}}}`),
		[]byte(`{"version":1,"bar":{"layout":{"right":["omarchy.audio"]}},"disabledPlugins":["a-weather-app.weather"]}`),
	} {
		write(current)
		if changed, err := restoreWeatherPlacement(path, placement); err != nil || changed {
			t.Fatal("updated layout or disable marker was overwritten", changed, err)
		}
		if got, err := os.ReadFile(path); err != nil || !bytes.Equal(got, current) {
			t.Fatal("existing bar configuration changed", err)
		}
	}
}
