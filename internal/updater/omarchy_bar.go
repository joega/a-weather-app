package updater

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"syscall"

	"github.com/joega/a-weather-app/internal/safeio"
)

const (
	weatherWidgetID = "a-weather-app.weather"
	barConfigLimit  = 1 << 20
	barEntryLimit   = 8192
)

var barSections = [...]string{"left", "centerBegin", "center", "centerEnd", "right", "tray"}

// Keep just the weather entry in the journal. The rest of shell.json always
// comes from the live configuration, including changes made during an update.
type barWidgetPlacement struct {
	Section string `json:"section"`
	Index   int    `json:"index"`
	Entry   []byte `json:"entry"`
}

type omarchyBarConfig struct {
	raw    []byte
	shell  map[string]json.RawMessage
	bar    map[string]json.RawMessage
	layout map[string][]json.RawMessage
}

func readOmarchyBarConfig(path string) (omarchyBarConfig, error) {
	var config omarchyBarConfig
	var err error
	config.raw, err = safeio.ReadFile(path, barConfigLimit)
	if err != nil {
		return config, err
	}
	var version int
	if json.Unmarshal(config.raw, &config.shell) != nil ||
		json.Unmarshal(config.shell["version"], &version) != nil || version != 1 ||
		json.Unmarshal(config.shell["bar"], &config.bar) != nil ||
		json.Unmarshal(config.bar["layout"], &config.layout) != nil || config.layout == nil {
		return config, errors.New("unsupported Omarchy bar configuration")
	}
	return config, nil
}

func isWeatherWidget(entry json.RawMessage) bool {
	var id string
	if json.Unmarshal(entry, &id) == nil {
		return id == weatherWidgetID
	}
	var widget struct{ ID string }
	return json.Unmarshal(entry, &widget) == nil && widget.ID == weatherWidgetID
}

func (c omarchyBarConfig) weatherPlacement() *barWidgetPlacement {
	for _, section := range barSections {
		for index, entry := range c.layout[section] {
			if isWeatherWidget(entry) {
				return &barWidgetPlacement{Section: section, Index: index, Entry: bytes.Clone(entry)}
			}
		}
	}
	return nil
}

func (l *LinuxInstallation) omarchyBarConfigPath() string {
	home, err := os.UserHomeDir()
	if err != nil || !filepath.IsAbs(home) {
		return ""
	}
	// Omarchy's live bar reads from HOME, even where XDG_CONFIG_HOME differs.
	omarchy := filepath.Join(home, ".config", "omarchy")
	if l.PluginRoot != filepath.Join(omarchy, "plugins", weatherWidgetID) {
		return ""
	}
	return filepath.Join(omarchy, "shell.json")
}

func (l *LinuxInstallation) captureWeatherPlacement() *barWidgetPlacement {
	path := l.omarchyBarConfigPath()
	if path == "" || ownedDirectory(filepath.Dir(path)) != nil {
		return nil
	}
	config, err := readOmarchyBarConfig(path)
	if err != nil {
		return nil
	}
	placement := config.weatherPlacement()
	if placement != nil && len(placement.Entry) > barEntryLimit {
		return nil
	}
	return placement
}

func restoreWeatherPlacement(path string, placement *barWidgetPlacement) (bool, error) {
	if placement == nil || path == "" {
		return false, nil
	}
	if placement.Index < 0 || !slices.Contains(barSections[:], placement.Section) ||
		len(placement.Entry) > barEntryLimit || !isWeatherWidget(placement.Entry) {
		return false, errors.New("invalid weather bar placement")
	}
	dir := filepath.Dir(path)
	if err := ownedDirectory(dir); err != nil {
		return false, err
	}
	original, err := os.Lstat(path)
	if err != nil {
		return false, err
	}
	if stat, ok := original.Sys().(*syscall.Stat_t); !ok || !original.Mode().IsRegular() || stat.Uid != uint32(os.Geteuid()) {
		return false, errors.New("weather bar configuration is not an owned regular file")
	}
	config, err := readOmarchyBarConfig(path)
	if err != nil {
		return false, err
	}
	// A widget that survived or was moved or edited already has its settings.
	if config.weatherPlacement() != nil {
		return false, nil
	}
	var disabled []string
	if json.Unmarshal(config.shell["disabledPlugins"], &disabled) == nil && slices.Contains(disabled, weatherWidgetID) {
		return false, nil
	}
	entries := config.layout[placement.Section]
	config.layout[placement.Section] = slices.Insert(entries, min(placement.Index, len(entries)), json.RawMessage(placement.Entry))
	config.bar["layout"], err = json.Marshal(config.layout)
	if err != nil {
		return false, err
	}
	config.shell["bar"], err = json.Marshal(config.bar)
	if err != nil {
		return false, err
	}
	repaired, err := json.MarshalIndent(config.shell, "", "  ")
	if err != nil {
		return false, err
	}
	if len(repaired)+1 > barConfigLimit {
		return false, errors.New("restored Omarchy bar configuration is too large")
	}
	temp, err := os.CreateTemp(dir, ".weather-bar-")
	if err != nil {
		return false, err
	}
	defer os.Remove(temp.Name())
	defer temp.Close()
	if err = temp.Chmod(original.Mode().Perm()); err != nil {
		return false, err
	}
	if _, err = temp.Write(append(repaired, '\n')); err != nil {
		return false, err
	}
	if err = temp.Sync(); err != nil {
		return false, err
	}
	if err = temp.Close(); err != nil {
		return false, err
	}
	current, err := os.Lstat(path)
	if err != nil {
		return false, err
	}
	latest, err := safeio.ReadFile(path, barConfigLimit)
	if err != nil {
		return false, err
	}
	if !os.SameFile(original, current) || !bytes.Equal(config.raw, latest) {
		return false, errors.New("bar configuration changed while restoring the weather widget")
	}
	if err = os.Rename(temp.Name(), path); err != nil {
		return false, err
	}
	return true, nil
}
