package updater

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
)

// The network fetch is redirected to a private repository, but preflight,
// fast-forward, validation and rollback use the real git commands.
func TestPluginRuntimeUpdateAndRollback(t *testing.T) {
	for _, scenario := range []string{"success", "validation_failure", "dirty", "dirty_at_activation", "dirty_after_merge", "removed_at_activation", "bar_entry_lost", "bar_entry_lost_rollback"} {
		t.Run(scenario, func(t *testing.T) {
			l, pin := managedFixture(t)
			remote := filepath.Join(privateState(t), "upstream")
			plugin := filepath.Join(privateState(t), "plugin")
			testBar := strings.HasPrefix(scenario, "bar_entry_lost")
			var barConfig string
			barBefore := `{"version":1,"bar":{"position":"bottom","layout":{"right":["clock",{"id":"a-weather-app.weather","compact":false,"projectPath":"/my project","extra":{"values":[false,2]}},"audio"]}}}`
			barLost := `{"version":1,"bar":{"position":"bottom","layout":{"right":["clock","audio"]}},"other_change":true}`
			barAfter := `{"version":1,"bar":{"position":"bottom","layout":{"right":["clock",{"id":"a-weather-app.weather","compact":false,"projectPath":"/my project","extra":{"values":[false,2]}},"audio"]}},"other_change":true}`
			writeBar := func(content string) {
				t.Helper()
				if err := os.WriteFile(barConfig, []byte(content), 0600); err != nil {
					t.Fatal(err)
				}
			}
			if testBar {
				home := privateState(t)
				t.Setenv("HOME", home)
				t.Setenv("XDG_CONFIG_HOME", filepath.Join(home, ".config"))
				plugin = DefaultPluginRoot()
				barConfig = filepath.Join(home, ".config", "omarchy", "shell.json")
				if err := os.MkdirAll(filepath.Dir(plugin), 0700); err != nil {
					t.Fatal(err)
				}
				writeBar(barBefore)
				executable := map[string][]byte{"a-weather-app": []byte("#!/bin/sh\nexit 0\n")}
				bundleFixture(t, l.RuntimeRoot, "0.51.5", executable)
				l.Source, pin = fixtureSource(t, "0.51.9", executable)
				if err := l.Config.Save(Status{State: "available", Installed: l.Config.Installed, Available: "0.51.9", Pin: &pin}); err != nil {
					t.Fatal(err)
				}
			}
			git := func(args ...string) string {
				t.Helper()
				cmd := exec.Command("git", args...)
				cmd.Env = append(os.Environ(), "GIT_CONFIG_NOSYSTEM=1", "GIT_CONFIG_GLOBAL=/dev/null", "GIT_AUTHOR_NAME=Fixture", "GIT_AUTHOR_EMAIL=fixture@example.invalid", "GIT_COMMITTER_NAME=Fixture", "GIT_COMMITTER_EMAIL=fixture@example.invalid")
				raw, e := cmd.CombinedOutput()
				if e != nil {
					t.Fatalf("git fixture: %v: %s", e, raw)
				}
				return strings.TrimSpace(string(raw))
			}
			git("init", "-b", "main", remote)
			file := filepath.Join(remote, "widget.qml")
			if e := os.WriteFile(file, []byte("old widget"), 0600); e != nil {
				t.Fatal(e)
			}
			git("-C", remote, "add", ".")
			git("-C", remote, "commit", "-m", "old plugin")
			oldCommit := git("-C", remote, "rev-parse", "HEAD")
			git("clone", remote, plugin)
			git("-C", plugin, "remote", "set-url", "origin", "https://github.com/joega/a-weather-app.git")
			if e := os.Mkdir(filepath.Join(remote, "packaging"), 0700); e != nil {
				t.Fatal(e)
			}
			pinBytes, _ := json.Marshal(pin)
			if e := os.WriteFile(filepath.Join(remote, "packaging/release-lock.json"), pinBytes, 0600); e != nil {
				t.Fatal(e)
			}
			if e := os.WriteFile(file, []byte("new widget"), 0600); e != nil {
				t.Fatal(e)
			}
			git("-C", remote, "add", ".")
			git("-C", remote, "commit", "-m", "supported release")
			newCommit := git("-C", remote, "rev-parse", "HEAD")
			userFile := filepath.Join(plugin, "my-notes")
			l.PluginRoot = plugin
			reloads := 0
			l.command = func(ctx context.Context, name string, args ...string) (string, error) {
				if testBar && name == "omarchy" && strings.Join(args, " ") == "restart shell" {
					// Reproduce the missing entry observed after shell reload,
					// while another setting has changed independently.
					writeBar(barLost)
					return "", nil
				}
				if testBar && name == "omarchy-shell" && strings.Join(args, " ") == "-q shell reloadConfig" {
					reloads++
					got, err := os.ReadFile(barConfig)
					if err != nil {
						t.Fatal(err)
					}
					var actual, expected map[string]any
					if json.Unmarshal(got, &actual) != nil || json.Unmarshal([]byte(barAfter), &expected) != nil || !reflect.DeepEqual(actual, expected) {
						t.Fatalf("shell reload received the wrong layout: %s", got)
					}
					return "ok", nil
				}
				if name == "omarchy-plugin-validate" {
					if scenario == "dirty_after_merge" {
						if e := os.WriteFile(userFile, []byte("preserve my work"), 0600); e != nil {
							t.Fatal(e)
						}
						return "", errors.New("plugin changed during validation")
					}
					if scenario == "validation_failure" {
						return "", errors.New("fixture validator rejected plugin")
					}
					return "", nil
				}
				if name == "git" && len(args) > 2 && args[2] == "fetch" {
					args = []string{"-C", plugin, "fetch", "--quiet", remote, "refs/heads/main"}
				}
				return (&LinuxInstallation{}).run(ctx, name, args...)
			}
			if scenario == "dirty" {
				if e := os.WriteFile(userFile, []byte("preserve my work"), 0600); e != nil {
					t.Fatal(e)
				}
			}
			f := &fileInstallation{LinuxInstallation: l, realStart: testBar, failStartup: scenario == "bar_entry_lost_rollback"}
			if scenario == "dirty_at_activation" {
				f.beforeStop = func() {
					if e := os.WriteFile(userFile, []byte("preserve my work"), 0600); e != nil {
						t.Fatal(e)
					}
				}
			}
			if scenario == "removed_at_activation" {
				f.beforeStop = func() {
					if e := os.Rename(plugin, plugin+"-preserved"); e != nil {
						t.Fatal(e)
					}
				}
			}
			err := (Engine{Config: l.Config, Installation: f}).Run(context.Background())
			success := scenario == "success" || scenario == "bar_entry_lost"
			if (err == nil) != success {
				t.Fatal("unexpected result", err)
			}
			wantCommit, wantRuntime := oldCommit, "releases/v0.51.5"
			if success {
				wantCommit, wantRuntime = newCommit, "releases/v0.51.9"
			}
			if testBar {
				wantReloads := 1
				if f.failStartup {
					wantReloads = 2
				}
				if reloads != wantReloads {
					t.Fatalf("widget was not restored after every shell restart: %d, want %d", reloads, wantReloads)
				}
			}
			if scenario == "dirty_after_merge" {
				wantCommit = newCommit
			}
			checkPlugin := plugin
			if scenario == "removed_at_activation" {
				checkPlugin = plugin + "-preserved"
			}
			if got := git("-C", checkPlugin, "rev-parse", "HEAD"); got != wantCommit {
				t.Fatal("plugin revision", got, wantCommit)
			}
			if got, e := os.Readlink(filepath.Join(l.DataRoot, "current")); e != nil || got != wantRuntime {
				t.Fatal("runtime selection", got, e)
			}
			if scenario == "dirty" || scenario == "dirty_at_activation" || scenario == "dirty_after_merge" {
				raw, e := os.ReadFile(userFile)
				if e != nil || !bytes.Equal(raw, []byte("preserve my work")) {
					t.Fatal("user changes lost", e)
				}
				if scenario == "dirty" && len(f.started) != 0 {
					t.Fatal("dirty plugin caused app restart")
				}
			}
			if scenario == "dirty_at_activation" || scenario == "dirty_after_merge" || scenario == "removed_at_activation" {
				if len(f.started) != 1 || !f.started[0] || l.Config.Status().State != "rolled_back" || !strings.Contains(l.Config.Status().Message, "preserved") {
					t.Fatal("user changes prevented prior app restarting", f.started, l.Config.Status())
				}
			}
			if scenario == "validation_failure" && l.Config.Status().State != "rolled_back" {
				t.Fatal(l.Config.Status())
			}
		})
	}
}
