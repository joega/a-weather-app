package buildmeta

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/joega/a-weather-app/internal/ipc"
	"github.com/joega/a-weather-app/internal/weather"
)

// Run after assembling the native runtime, including against the packaged app.
// The regular Go suite runs before those artifacts exist.
func TestQuickshellWidgetRealAppLifecycle(t *testing.T) {
	app := os.Getenv("WEATHER_WIDGET_GO_APP")
	if app == "" {
		t.Skip("WEATHER_WIDGET_GO_APP must name an assembled Go/Qt runtime")
	}
	for _, packaged := range []bool{false, true} {
		for _, external := range []bool{false, true} {
			t.Run(fmt.Sprintf("packaged=%t/external=%t", packaged, external), func(t *testing.T) {
				testWidgetRealApp(t, app, packaged, external, false, 0)
			})
		}
	}
}

// Reproduce a close that destroys the service while the widget still owns its
// launching helper. The next click must survive that helper's asynchronous exit.
func TestQuickshellWidgetRapidShutdownClicks(t *testing.T) {
	app := os.Getenv("WEATHER_WIDGET_GO_APP")
	if app == "" {
		t.Skip("WEATHER_WIDGET_GO_APP must name an assembled Go/Qt runtime")
	}
	for _, packaged := range []bool{false, true} {
		for _, external := range []bool{false, true} {
			for _, clicks := range []int{1, 2, 3} {
				t.Run(fmt.Sprintf("packaged=%t/external=%t/clicks=%d", packaged, external, clicks), func(t *testing.T) {
					testWidgetRealApp(t, app, packaged, external, true, clicks)
				})
			}
		}
	}
}

func TestQuickshellWidgetWindowFailureBudget(t *testing.T) {
	app := os.Getenv("WEATHER_WIDGET_GO_APP")
	if app == "" {
		t.Skip("WEATHER_WIDGET_GO_APP must name an assembled Go/Qt runtime")
	}
	for _, packaged := range []bool{false, true} {
		t.Run(fmt.Sprintf("packaged=%t", packaged), func(t *testing.T) {
			testWidgetRealApp(t, app, packaged, false, true, -1)
		})
	}
}

func TestQuickshellWidgetPointerDoubleClick(t *testing.T) {
	app := os.Getenv("WEATHER_WIDGET_GO_APP")
	if app == "" {
		t.Skip("WEATHER_WIDGET_GO_APP must name an assembled Go/Qt runtime")
	}
	for _, packaged := range []bool{false, true} {
		t.Run(fmt.Sprintf("packaged=%t", packaged), func(t *testing.T) {
			testWidgetRealApp(t, app, packaged, false, true, -2)
		})
	}
}

func TestQuickshellWidgetSlowShutdownClicks(t *testing.T) {
	app := os.Getenv("WEATHER_WIDGET_GO_APP")
	if app == "" {
		t.Skip("WEATHER_WIDGET_GO_APP must name an assembled Go/Qt runtime")
	}
	for _, packaged := range []bool{false, true} {
		t.Run(fmt.Sprintf("packaged=%t", packaged), func(t *testing.T) {
			testWidgetRealApp(t, app, packaged, false, true, 4)
		})
	}
}

func testWidgetRealApp(t *testing.T, app string, packaged, external, shutdown bool, clicks int) {
	qs, err := exec.LookPath("quickshell")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := exec.LookPath("python3"); err != nil {
		t.Fatal(err)
	}
	app, err = filepath.Abs(app)
	if err != nil {
		t.Fatal(err)
	}
	root := filepath.Dir(app)
	if filepath.Base(root) == "build" {
		root = filepath.Dir(root)
	}
	shell := os.Getenv("OMARCHY_SHELL_ROOT")
	if shell == "" {
		shell = "/usr/share/omarchy/shell"
	}
	dir, err := os.MkdirTemp("/tmp", "awu-live-")
	if err != nil {
		t.Fatal(err)
	}
	defer os.RemoveAll(dir)
	for _, name := range []string{"runtime", "config", "state", "data", "cache"} {
		if err := os.Mkdir(filepath.Join(dir, name), 0700); err != nil {
			t.Fatal(err)
		}
	}
	for _, module := range []string{"Ui", "Commons"} {
		if err := os.Symlink(filepath.Join(shell, module), filepath.Join(dir, module)); err != nil {
			t.Fatal(err)
		}
	}
	for _, name := range []string{"WeatherWidget.qml", "Translations.js"} {
		raw, err := os.ReadFile(filepath.Join("../../quickshell/a-weather-app.weather", name))
		if err != nil {
			t.Fatal(err)
		}
		writeRuntimeFixture(t, filepath.Join(dir, name), raw, 0600)
	}
	if packaged {
		if output, err := exec.Command("bash", "../../scripts/package_widget.sh", filepath.Join(dir, "WeatherWidget.qml")).CombinedOutput(); err != nil {
			t.Fatal(err, string(output))
		}
		if err := os.Remove(filepath.Join(dir, "Translations.js")); err != nil {
			t.Fatal(err)
		}
	}
	now := time.Now().UTC()
	stamp := now.Format(time.RFC3339)
	forecast := ipc.M{"schema_version": 1, "location": weather.DefaultLocation(), "fetched_at": stamp, "current": ipc.M{"time": stamp, "condition": "clear", "temperature_c": 15, "is_day": true}, "hourly": []any{}, "daily": []any{}, "alerts": ipc.M{"status": "available", "fetched_at": stamp, "items": []any{}}}
	for name, value := range map[string]any{
		"forecast.json": forecast,
		"controls.json": ipc.M{"units": "F", "language": "en"},
		// Keep a genuine hidden Qt window and service alive without displaying
		// notifications or touching the user's desktop notification service.
		"notifications.json": ipc.M{"schema_version": 1, "settings": ipc.M{"enabled": true, "quiet_enabled": false, "quiet_start": 22, "quiet_end": 7, "probability": 50}, "snoozed_until": now.Unix() + 3600, "events": []any{}},
	} {
		if shutdown && name == "notifications.json" {
			continue
		}
		raw, err := json.Marshal(value)
		if err != nil {
			t.Fatal(err)
		}
		writeRuntimeFixture(t, filepath.Join(dir, "state", name), raw, 0600)
	}
	env := append(os.Environ(), "HOME="+dir, "LANGUAGE=en", "XDG_CONFIG_HOME="+dir+"/config", "XDG_STATE_HOME="+dir+"/state", "XDG_DATA_HOME="+dir+"/data", "XDG_CACHE_HOME="+dir+"/cache", "XDG_RUNTIME_DIR="+dir+"/runtime", "HYPRLAND_INSTANCE_SIGNATURE=", "WAYLAND_DISPLAY=", "DISPLAY=", "DBUS_SESSION_BUS_ADDRESS=", "QT_QPA_PLATFORM=offscreen", "QT_QPA_PLATFORMTHEME=generic", "QT_QUICK_CONTROLS_STYLE=Basic", "QT_IM_MODULE=none", "QT_QUICK_BACKEND=software", "WEATHER_WIDGET_GO_APP="+app, "WEATHER_WIDGET_APP_ROOT="+root)
	probe := exec.Command(app, "--state-dir", dir+"/state", "--print-socket")
	probe.Env = env
	socket, err := probe.Output()
	if err != nil {
		t.Fatal(err)
	}
	path := strings.TrimSpace(string(socket))
	defer func() {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_, _ = ipc.Call(ctx, path, ipc.M{"op": "quit"})
	}()
	reopenClicks := clicks
	if clicks == 4 {
		reopenClicks = 1
	}
	env = append(env, "WEATHER_WIDGET_SOCKET="+path, fmt.Sprintf("WEATHER_WIDGET_EXTERNAL=%t", external), fmt.Sprintf("WEATHER_WIDGET_SHUTDOWN=%t", shutdown), fmt.Sprintf("WEATHER_WIDGET_REOPEN_CLICKS=%d", reopenClicks), fmt.Sprintf("WEATHER_WIDGET_SLOW_SHUTDOWN=%t", clicks == 4))
	if external {
		log, err := os.Create(filepath.Join(dir, "external.log"))
		if err != nil {
			t.Fatal(err)
		}
		defer log.Close()
		service := exec.Command(app, "--service", "--offline", "--state-dir", dir+"/state", "--root", root)
		service.Env, service.Stdout, service.Stderr = env, log, log
		if err := service.Start(); err != nil {
			t.Fatal(err)
		}
		defer func() { _ = service.Process.Signal(os.Interrupt); _ = service.Wait() }()
		ready := false
		for deadline := time.Now().Add(5 * time.Second); time.Now().Before(deadline); {
			ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
			reply, err := ipc.Call(ctx, path, ipc.M{"op": "window_status"})
			cancel()
			if err == nil && reply["visible"] == true {
				ready = true
				break
			}
			time.Sleep(50 * time.Millisecond)
		}
		if !ready {
			raw, _ := os.ReadFile(log.Name())
			t.Fatal("external Qt app did not become ready", string(raw))
		}
	}
	// Network refresh/update behavior has separate acceptance tests. This
	// fixture exercises the actual offline core and native frontend only.
	helper := `#!/usr/bin/bash
set -euo pipefail
printf '%s\n' "$*" >> "$HOME/actions"
case " $* " in
  *' --check-updates '*|*' --refresh-bar '*) exit 0 ;;
  *' --fixture-celsius '*) exec python3 "$HOME/control.py" ;;
esac
if [[ ${WEATHER_WIDGET_REOPEN_CLICKS} == -1 && " $* " != *' --bar '* ]]; then exit 1; fi
if [[ ${WEATHER_WIDGET_SHUTDOWN} == true && " $* " != *' --bar '* ]]; then
 "$WEATHER_WIDGET_GO_APP" "$@" --offline --root "$WEATHER_WIDGET_APP_ROOT"
 # Model the still-owned helper/guardian after the native window disappears.
 if [[ $WEATHER_WIDGET_SLOW_SHUTDOWN == true && " $* " != *' --existing-window '* ]]; then sleep 4; else sleep 1.2; fi
else
 exec "$WEATHER_WIDGET_GO_APP" "$@" --offline --root "$WEATHER_WIDGET_APP_ROOT"
fi
`
	writeRuntimeFixture(t, dir+"/helper/a-weather-app", []byte(helper), 0700)
	writeRuntimeFixture(t, dir+"/control.py", []byte(`import json, os, socket
with socket.socket(socket.AF_UNIX) as client:
    client.settimeout(3)
    client.connect(os.environ["WEATHER_WIDGET_SOCKET"])
    client.sendall(json.dumps({"version": 1, "request_id": 1, "op": "set_controls", "controls": {"units": "C"}}).encode() + b"\n")
    reply = json.loads(client.makefile("rb").readline(1048576))
    assert reply["ok"] is True, reply
`), 0600)
	writeRuntimeFixture(t, dir+"/shell.qml", []byte(widgetLifecycleQML), 0600)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, qs, "--path", dir+"/shell.qml", "--no-color")
	cmd.Env = env
	output, err := cmd.CombinedOutput()
	if err != nil || !strings.Contains(string(output), "WEATHER_REAL_WIDGET_LIFECYCLE_OK") {
		t.Fatal("real widget lifecycle failed", err, string(output))
	}
	for _, problem := range []string{"TypeError:", "ReferenceError:", "Unable to assign", "LIFECYCLE_FAILURE"} {
		if strings.Contains(string(output), problem) {
			t.Fatal("widget QML failed", string(output))
		}
	}
	actions, err := os.ReadFile(dir + "/actions")
	if shutdown {
		if err != nil || !strings.Contains(string(actions), "--show-window") {
			t.Fatal("missing rapid-click launch", err, string(actions))
		}
		if clicks == -1 && (strings.Count(string(actions), "--show-window") < 1 || strings.Count(string(actions), "--show-window") > 20) {
			t.Fatal("window failure retries escaped the budget", string(actions))
		}
		return
	}
	if err != nil || !strings.Contains(string(actions), "--show-window") || !strings.Contains(string(actions), "--hide-window") {
		t.Fatal("unexpected lifecycle actions", err, string(actions))
	}
}

const widgetLifecycleQML = `import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
ShellRoot {
    property int step: 0
    property int ticks: 0
    property int hiddenTick: 0
    TestEvent { id: pointerEvents }
    function fail() { console.error("LIFECYCLE_FAILURE step=" + step); Qt.quit(); }
    FloatingWindow {
        implicitWidth: 500; implicitHeight: 50
        WeatherWidget {
            id: widget
            width: 500; height: 50
            settings: ({projectPath: Quickshell.env("HOME") + "/helper", statePath: Quickshell.env("HOME") + "/state"})
        }
        Process {
            id: changeUnits
            command: [Quickshell.env("HOME") + "/helper/a-weather-app", "--fixture-celsius"]
            onExited: code => { if (code !== 0) fail(); }
        }
        Timer {
            interval: 100; running: true; repeat: true
            onTriggered: {
                if (++ticks > 220) { fail(); return; }
                switch (step) {
                case 0:
                    if (widget.windowActionsSupported && widget.label.startsWith("59°")) {
                        if (Quickshell.env("WEATHER_WIDGET_REOPEN_CLICKS") === "-1") { widget.open(); hiddenTick = ticks; step = 30; break; }
                        if (Quickshell.env("WEATHER_WIDGET_EXTERNAL") === "true") widget.open();
                        else widget.activateWidget();
                        step++;
                    }
                    break;
                case 1:
                    // A real bar click must retain cold-launch ownership beyond
                    // the three-second deadline used for short IPC commands.
                    if (widget.opened && ticks > 40) {
                        if (Quickshell.env("WEATHER_WIDGET_REOPEN_CLICKS") === "-2") {
                            if (!pointerEvents.mouseDoubleClickSequence(widget, 250, 25, Qt.LeftButton, Qt.NoModifier, 0)) { fail(); return; }
                            hiddenTick = ticks; step = 40;
                        } else if (Quickshell.env("WEATHER_WIDGET_SHUTDOWN") === "true") { widget.toggle(); step = 20; }
                        else { widget.close(); step++; }
                    }
                    break;
                case 2:
                    if (!widget.opened) { widget.open(); step++; }
                    break;
                case 3:
                    if (widget.opened) { widget.open(); step++; }
                    break;
                case 4:
                    // An explicit second show must leave the window visible.
                    if (ticks % 10 === 0 && widget.opened) { widget.toggle(); step++; }
                    break;
                case 5:
                    if (!widget.opened) { hiddenTick = ticks; step++; }
                    break;
                case 6:
                    // Let the bounded visibility observations finish first,
                    // so they cannot mask a broken saved-settings watcher.
                    if (ticks - hiddenTick >= 35) { changeUnits.running = true; step++; }
                    break;
                case 7:
                    // No explicit refresh here: the real core's atomic save
                    // must notify the widget while its app remains hidden.
                    if (widget.label.startsWith("15°")) { widget.toggle(); step++; }
                    break;
                case 40:
                    if (widget.opened && ticks - hiddenTick > 30) { console.log("WEATHER_REAL_WIDGET_LIFECYCLE_OK"); Qt.quit(); }
                    break;
                case 30:
                    // A permanently failed launcher must stop retrying, while
                    // unrelated bar reads continue to work. Count actual
                    // helper invocations in Go after an additional quiet wait.
                    if (widget.requestedWindowState < 0 && ticks - hiddenTick > 125 && widget.label.startsWith("59°")) {
                        console.log("WEATHER_REAL_WIDGET_LIFECYCLE_OK"); Qt.quit();
                    }
                    break;
                case 20:
                    // The native window is gone, but its owned helper is still
                    // exiting. No artificial pause between observing close and
                    // the user's second click.
                    if (!widget.opened) {
                        for (let i = 0; i < Number(Quickshell.env("WEATHER_WIDGET_REOPEN_CLICKS")); i++) widget.toggle();
                        hiddenTick = ticks; step++;
                    }
                    break;
                case 21:
                    if (widget.opened === (Number(Quickshell.env("WEATHER_WIDGET_REOPEN_CLICKS")) % 2 === 1) && ticks - hiddenTick > 25) { console.log("WEATHER_REAL_WIDGET_LIFECYCLE_OK"); Qt.quit(); }
                    break;
                case 8:
                    if (widget.opened) { console.log("WEATHER_REAL_WIDGET_LIFECYCLE_OK"); Qt.quit(); }
                    break;
                }
            }
        }
    }
}
`
