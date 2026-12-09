package updater

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"
)

const desktopFixtureRoot = "WEATHER_DESKTOP_FIXTURE_ROOT"
const abandonedFixtureRoot = "WEATHER_ABANDONED_FIXTURE_ROOT"

// The updater deliberately detaches from its launcher. A separate test process
// owns teardown so it can still retire the fixture after the runner is killed.
func watchDesktopFixture(t *testing.T, root string) {
	t.Helper()
	read, owner, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	defer read.Close()
	cleanup := exec.Command(os.Args[0], "-test.run=^TestDesktopFixtureCleanup$")
	cleanup.Env = append(os.Environ(), desktopFixtureRoot+"="+root)
	cleanup.ExtraFiles = []*os.File{read}
	cleanup.Stdout, cleanup.Stderr = os.Stdout, os.Stderr
	cleanup.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := cleanup.Start(); err != nil {
		owner.Close()
		t.Fatal(err)
	}
	t.Cleanup(func() {
		owner.Close()
		if err := cleanup.Wait(); err != nil {
			t.Errorf("desktop fixture watchdog: %v", err)
		}
	})
}

func TestDesktopFixtureCleanup(t *testing.T) {
	root := os.Getenv(desktopFixtureRoot)
	if root == "" {
		return
	}
	parent, err := filepath.EvalSymlinks(os.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	root, err = filepath.EvalSymlinks(root)
	if err != nil {
		t.Fatal(err)
	}
	if filepath.Dir(root) != parent || !strings.HasPrefix(filepath.Base(root), "awu-") {
		t.Fatal("desktop fixture must own a private temporary directory")
	}
	if err := ownedDirectory(root); err != nil {
		t.Fatal(err)
	}
	info, err := os.Stat(root)
	if err != nil || info.Mode().Perm() != 0700 || info.Sys().(*syscall.Stat_t).Uid != uint32(os.Geteuid()) {
		t.Fatal("desktop fixture directory must be private and owned by the test user")
	}
	owner := os.NewFile(3, "desktop-fixture-owner")
	defer owner.Close()
	var end [1]byte
	if _, err := owner.Read(end[:]); err != io.EOF {
		t.Fatalf("desktop fixture owner pipe: %v", err)
	}
	if err := stopDesktopFixture(root); err != nil {
		t.Fatal(err)
	}
	if err := os.RemoveAll(root); err != nil {
		t.Fatal(err)
	}
}

func TestDesktopFixtureCleanupAfterOwnerExit(t *testing.T) {
	if root := os.Getenv(abandonedFixtureRoot); root != "" {
		watchDesktopFixture(t, root)
		child := exec.Command(filepath.Join(root, "a-weather-app"), "60")
		child.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
		if err := child.Start(); err != nil {
			t.Fatal(err)
		}
		// Exercise the EOF path without letting the owner's t.Cleanup run.
		os.Exit(0)
	}
	root, err := os.MkdirTemp("", "awu-")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		_ = stopDesktopFixture(root)
		_ = os.RemoveAll(root)
	})
	raw, err := os.ReadFile("/usr/bin/sleep")
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "a-weather-app"), raw, 0700); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	owner := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestDesktopFixtureCleanupAfterOwnerExit$")
	owner.Env = append(os.Environ(), abandonedFixtureRoot+"="+root)
	if output, err := owner.CombinedOutput(); err != nil {
		t.Fatalf("desktop fixture owner: %v\n%s", err, output)
	}
	if _, err := os.Lstat(root); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("watchdog did not retire the detached fixture: %v", err)
	}
}

func stopDesktopFixture(root string) error {
	started := time.Now()
	for {
		entries, err := os.ReadDir("/proc")
		if err != nil {
			return err
		}
		remaining := 0
		signal := syscall.SIGTERM
		if time.Since(started) >= time.Second {
			signal = syscall.SIGKILL
		}
		for _, entry := range entries {
			pid, err := strconv.Atoi(entry.Name())
			if err != nil {
				continue
			}
			path := filepath.Join("/proc", entry.Name())
			if !desktopFixtureProcess(path, root) {
				continue
			}
			process, err := os.FindProcess(pid)
			if err != nil {
				if desktopFixtureProcess(path, root) {
					remaining++
				}
				continue
			}
			// Recheck ownership after opening the process handle.
			if desktopFixtureProcess(path, root) {
				err = process.Signal(signal)
				if !errors.Is(err, os.ErrProcessDone) {
					remaining++
				}
			}
			process.Release()
		}
		if remaining == 0 {
			return nil
		}
		if time.Since(started) >= 4*time.Second {
			return fmt.Errorf("desktop fixture teardown left %d processes", remaining)
		}
		time.Sleep(50 * time.Millisecond)
	}
}

func desktopFixtureProcess(proc, root string) bool {
	exe, err := os.Readlink(filepath.Join(proc, "exe"))
	if err != nil || !strings.HasPrefix(exe, root+"/") {
		return false
	}
	switch filepath.Base(strings.TrimSuffix(exe, " (deleted)")) {
	case "a-weather-app", "a-weather-app-qt":
		info, err := os.Stat(proc)
		return err == nil && info.Sys().(*syscall.Stat_t).Uid == uint32(os.Geteuid())
	}
	return false
}
