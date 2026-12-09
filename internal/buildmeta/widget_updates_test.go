package buildmeta

import (
	"context"
	"fmt"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestQuickshellWidgetUpdateActions(t *testing.T) {
	for _, packaged := range []bool{false, true} {
		t.Run(fmt.Sprintf("packaged=%t", packaged), func(t *testing.T) { testQuickshellWidgetUpdateActions(t, packaged) })
	}
}

func testQuickshellWidgetUpdateActions(t *testing.T, packaged bool) {
	qs, e := exec.LookPath("quickshell")
	if e != nil {
		if os.Getenv("WEATHER_REQUIRE_BAR_TEST") == "1" {
			t.Fatal("Quickshell is required for release widget checks")
		}
		t.Skip("Quickshell is needed for the isolated bar interaction test")
	}
	shell := os.Getenv("OMARCHY_SHELL_ROOT")
	if shell == "" {
		shell = "/usr/share/omarchy/shell"
	}
	if _, e = os.Stat(filepath.Join(shell, "Ui/PopupCard.qml")); e != nil {
		if os.Getenv("WEATHER_REQUIRE_BAR_TEST") == "1" {
			t.Fatal("Omarchy modules are required for release widget checks", e)
		}
		t.Skip("Omarchy UI components are needed for the bar interaction test")
	}
	dir, e := os.MkdirTemp("/tmp", "awu-bar-")
	if e != nil {
		t.Fatal(e)
	}
	defer os.RemoveAll(dir)
	for _, module := range []string{"Ui", "Commons"} {
		if e = os.Symlink(filepath.Join(shell, module), filepath.Join(dir, module)); e != nil {
			t.Fatal(e)
		}
	}
	raw, e := os.ReadFile("../../quickshell/a-weather-app.weather/WeatherWidget.qml")
	if e != nil {
		t.Fatal(e)
	}
	writeRuntimeFixture(t, filepath.Join(dir, "WeatherWidget.qml"), raw, 0600)
	translations, err := os.ReadFile("../../quickshell/a-weather-app.weather/Translations.js")
	if err != nil {
		t.Fatal(err)
	}
	writeRuntimeFixture(t, filepath.Join(dir, "Translations.js"), translations, 0600)
	if packaged {
		cmd := exec.Command("bash", "../../scripts/package_widget.sh", filepath.Join(dir, "WeatherWidget.qml"))
		if output, err := cmd.CombinedOutput(); err != nil {
			t.Fatal(err, string(output))
		}
		if err := os.Remove(filepath.Join(dir, "Translations.js")); err != nil {
			t.Fatal(err)
		}
	}
	helper := `#!/usr/bin/bash
set -euo pipefail
printf '%s %s\n' "$LANGUAGE" "$*" >> "$HOME/actions"
if [[ " $* " == *' --bar '* ]]; then
printf '%s\n' '{"schema_version":1,"label":"20°C","tooltip":"Saved weather","freshness":"fresh","home_alerts_action":true,"window_actions":["show","hide"],"compact":{"temperature":"20°","condition":"clear","is_day":true,"alert_count":1,"alert_severity":"Moderate"},"update":{"state":"available","installed":"0.51.5","available":"0.51.9","message":"A new version is ready","checked_at":1}}'
fi
`
	writeRuntimeFixture(t, filepath.Join(dir, "helper/a-weather-app"), []byte(helper), 0700)
	qml := `import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui as OmarchyUi
ShellRoot {
    FloatingWindow {
        id: fixtureWindow
        implicitWidth: 500; implicitHeight: 50
        OmarchyUi.PluginBarApi {
            id: fixtureBar
            pluginId: "a-weather-app.weather"
            moduleName: pluginId
            barSize: 30
            barForeground: "#f0f5fc"
            fontFamily: "monospace"
            shell: QtObject {
                property int writes: 0
                function updateEntryInline(id, entry) {
                    if (id !== "a-weather-app.weather" || entry.projectPath !== "" || entry.retained !== "yes" || typeof entry.compact !== "boolean") throw "invalid compact settings write";
                    writes++;
                    return true;
                }
            }
        }
        WeatherWidget {
            id: compactWidget
            bar: fixtureBar
            settings: ({projectPath: "", retained: "yes"})
        }
        WeatherApp.AlertsPanel { id: appAlerts; visible: false }
        function named(item, name) {
            if (item.objectName === name) return item;
            for (const child of item.children) {
                const found = named(child, name);
                if (found) return found;
            }
            return null;
        }
        function testCompact() {
            const snapshot = {schema_version: 1, label: "59° · Clear · 2 alerts", tooltip: "Saved place · Clear · Flood warning", freshness: "fresh", compact: {temperature: "59°", condition: "clear", is_day: true, alert_count: 2}};
            function accept() { compactWidget.buffer = JSON.stringify(snapshot); compactWidget.acceptRead(); }
            accept();
            if (!compactWidget.compact || compactWidget.alertIndicator !== "!") throw "compact must be the default";
            if (!compactWidget.setCompact(false) || compactWidget.compact || compactWidget.displayLabel !== snapshot.label) throw "full text preference was not respected";
            if (!compactWidget.setCompact(true) || !compactWidget.compact || compactWidget.alertIndicator !== "!" || !compactWidget.displayLabel.endsWith(" 59°")) throw "compact display did not activate";
            if (compactWidget.tooltip !== snapshot.tooltip || fixtureBar.shell.writes !== 2) throw "compact lost details or did not persist";
            const indicator = named(compactWidget, "weatherBarAlertIndicator");
            const label = named(compactWidget, "weatherBarLabel");
            if (!indicator || !label) throw "missing rendered bar text";
            for (const severity of ["Minor", "Moderate", "Severe", "Extreme", "Unknown"]) {
                snapshot.compact.alert_severity = severity; accept();
                const expected = appAlerts.accent(severity);
                for (const vertical of [false, true]) {
                    fixtureBar.vertical = vertical;
                    for (const compact of [false, true]) {
                        compactWidget.settings = {projectPath: "", retained: "yes", compact: compact};
                        label.parent.forceLayout();
                        if (!indicator.visible || indicator.text !== "!" || !Qt.colorEqual(indicator.color, expected)) throw "bar severity differs from app: " + severity;
                        if (!Qt.colorEqual(label.color, fixtureBar.barForeground)) throw "forecast text was tinted";
                        if (vertical ? indicator.y < label.y + label.height : indicator.x < label.x + label.width) throw "alert target overlaps the forecast";
                    }
                }
            }
            fixtureBar.vertical = false;
            for (const invalid of [undefined, null, "Critical", "#ff0000", "<img src=x>", 2, {severity: "Extreme"}]) {
                snapshot.compact.alert_severity = invalid; accept();
                if (!compactWidget.compact || compactWidget.alertSeverity !== "Unknown" || !Qt.colorEqual(indicator.color, appAlerts.accent("Unknown"))) throw "invalid severity did not stay neutral";
            }
            snapshot.compact.alert_severity = "Moderate"; accept();
            const day = compactWidget.conditionIcon();
            snapshot.compact.is_day = false; accept();
            if (compactWidget.conditionIcon() === day) throw "missing night icon";
            for (const condition of ["clear", "partly_cloudy", "cloudy", "fog", "drizzle", "rain", "snow", "sleet", "thunderstorm", "unknown"]) {
                snapshot.compact.condition = condition; accept();
                if (!compactWidget.compact || !compactWidget.conditionIcon()) throw "missing condition icon";
            }
            snapshot.freshness = "stale"; snapshot.compact.alert_count = null; accept();
            if (compactWidget.alertIndicator !== "?" || !compactWidget.displayLabel.endsWith(" ◷") || !Qt.colorEqual(compactWidget.alertColor, Commons.Color.muted)) throw "compact lost uncertainty or freshness";
            snapshot.freshness = "fresh"; snapshot.compact.alert_count = 0; accept();
            if (compactWidget.alertIndicator !== "") throw "zero alerts should not have an indicator";
            snapshot.compact.alert_count = 256; accept();
            if (compactWidget.alertIndicator !== "!") throw "alert indicator should not depend on the count";
            for (const invalid of [-1, 257, 1.5, "2", false]) {
                snapshot.compact.alert_count = invalid; accept();
                if (compactWidget.compact || compactWidget.displayLabel !== snapshot.label) throw "invalid compact count accepted";
            }
            snapshot.compact.alert_count = 2; snapshot.compact.temperature = "<img src=x>"; accept();
            if (compactWidget.compact) throw "invalid compact temperature accepted";
            delete snapshot.compact; accept();
            if (compactWidget.compact || compactWidget.displayLabel !== snapshot.label) throw "old runtime lost full label";
            if (!compactWidget.setCompact(false) || fixtureBar.shell.writes !== 3 || compactWidget.settings.retained !== "yes") throw "compact preference did not persist";
            console.log("WEATHER_BAR_COMPACT_OK");
        }
        FileView {
            id: languageWriter
            path: Quickshell.env("XDG_CONFIG_HOME") + "/omarchy/language"
        }
        WeatherWidget {
            id: widget
            width: 500; height: 50
            settings: ({projectPath: Quickshell.env("HOME") + "/helper", statePath: Quickshell.env("HOME") + "/state"})
        }
        Timer { interval: 800; running: true; onTriggered: {
            fixtureWindow.testCompact();
            if (widget.update.installed !== "0.51.5" || widget.update.available !== "0.51.9" || !widget.updateNotice) throw "missing update notice";
            if (widget.shellLanguage !== "es") throw "missing Omarchy language";
            if (widget.tr("Check for updates") === "Check for updates") throw "missing bundled translations";
            const alertInput = fixtureWindow.named(widget, "weatherBarAlertInput");
            if (!alertInput || !alertInput.enabled) throw "missing active Home alert target";
            alertInput.clicked(null);
            languageWriter.setText("fr\n");
            widget.activateWidget();
            widget.checkUpdates(true);
        } }
        Timer { interval: 1400; running: true; onTriggered: {
            if (widget.shellLanguage !== "fr" || widget.language !== "fr") throw "missing live Omarchy language switch";
            if (widget.tr("Check for updates") !== "Rechercher des mises à jour") throw "missing live translation";
            widget.installUpdate();
        } }
        Timer { interval: 2000; running: true; onTriggered: { console.log("WEATHER_BAR_UPDATE_ACTIONS_OK"); Qt.quit(); } }
    }
}
`
	uiRoot, err := filepath.Abs("../../ui/qml")
	if err != nil {
		t.Fatal(err)
	}
	uiURL := (&url.URL{Scheme: "file", Path: filepath.ToSlash(uiRoot)}).String()
	qml = strings.Replace(qml, "import qs.Ui as OmarchyUi\n", fmt.Sprintf("import qs.Ui as OmarchyUi\nimport %q as WeatherApp\n", uiURL), 1)
	writeRuntimeFixture(t, filepath.Join(dir, "shell.qml"), []byte(qml), 0600)
	for _, name := range []string{"runtime", "config", "state"} {
		if e = os.Mkdir(filepath.Join(dir, name), 0700); e != nil {
			t.Fatal(e)
		}
	}
	writeRuntimeFixture(t, filepath.Join(dir, "config/omarchy/language"), []byte("es\n"), 0600)
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, qs, "--path", filepath.Join(dir, "shell.qml"), "--no-color")
	cmd.Env = append(os.Environ(), "HOME="+dir, "XDG_CONFIG_HOME="+filepath.Join(dir, "config"), "XDG_STATE_HOME="+filepath.Join(dir, "state"), "XDG_RUNTIME_DIR="+filepath.Join(dir, "runtime"), "HYPRLAND_INSTANCE_SIGNATURE=", "WAYLAND_DISPLAY=", "DISPLAY=", "QT_QPA_PLATFORM=offscreen", "QT_QPA_PLATFORMTHEME=generic", "QT_QUICK_CONTROLS_STYLE=Basic", "QT_IM_MODULE=none", "QT_QUICK_BACKEND=software")
	output, e := cmd.CombinedOutput()
	if e != nil || !strings.Contains(string(output), "WEATHER_BAR_UPDATE_ACTIONS_OK") || !strings.Contains(string(output), "WEATHER_BAR_COMPACT_OK") {
		t.Fatal("bar fixture failed", e, string(output))
	}
	for _, problem := range []string{"TypeError:", "ReferenceError:", "Unable to assign", "missing update notice"} {
		if strings.Contains(string(output), problem) {
			t.Fatal("bar fixture reported a QML error", string(output))
		}
	}
	actions, e := os.ReadFile(filepath.Join(dir, "actions"))
	if e != nil || !strings.Contains(string(actions), "--show-home-alerts") || !strings.Contains(string(actions), "--force-update-check") || !strings.Contains(string(actions), "fr --state-dir") || !strings.Contains(string(actions), "--install-update") {
		t.Fatal("widget actions did not invoke update helpers", e, string(actions), string(output))
	}
}
