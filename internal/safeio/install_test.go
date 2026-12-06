package safeio

import (
	"os"
	"path/filepath"
	"testing"
)

func TestInstallDirectoryMigratesOnlySafeLeaf(t *testing.T) {
	for _, mode := range []os.FileMode{0700, 0750, 0755} {
		t.Run(mode.String(), func(t *testing.T) {
			parent := t.TempDir()
			if err := os.Chmod(parent, 0755); err != nil {
				t.Fatal(err)
			}
			leaf := filepath.Join(parent, "app")
			if err := os.Mkdir(leaf, 0700); err != nil {
				t.Fatal(err)
			}
			if err := os.WriteFile(filepath.Join(leaf, "marker"), []byte("retain data"), 0600); err != nil {
				t.Fatal(err)
			}
			if err := os.Chmod(leaf, mode); err != nil {
				t.Fatal(err)
			}
			before, err := os.Stat(leaf)
			if err != nil {
				t.Fatal(err)
			}
			if mode != 0700 {
				if d, err := OpenDir(leaf, false); err == nil {
					d.Close()
					t.Fatal("ordinary state reads must still reject legacy permissions")
				}
			}
			d, err := OpenInstallDir(leaf, false)
			if err != nil {
				t.Fatal(err)
			}
			d.Close()
			after, err := os.Stat(leaf)
			if err != nil || !os.SameFile(before, after) || after.Mode().Perm() != 0700 {
				t.Fatal("directory identity or private mode changed incorrectly", err)
			}
			ancestor, err := os.Stat(parent)
			if err != nil || ancestor.Mode().Perm() != 0755 {
				t.Fatal("ancestor permissions changed", err)
			}
			if raw, err := os.ReadFile(filepath.Join(leaf, "marker")); err != nil || string(raw) != "retain data" {
				t.Fatal("existing contents changed", err)
			}
		})
	}
}

func TestInstallDirectoryRejectsUnsafeModesWithoutRepair(t *testing.T) {
	for _, mode := range []os.FileMode{0777, 0775, 0555, 0700 | os.ModeSetgid, 0700 | os.ModeSticky} {
		t.Run(mode.String(), func(t *testing.T) {
			leaf := filepath.Join(t.TempDir(), "app")
			if err := os.Mkdir(leaf, 0700); err != nil {
				t.Fatal(err)
			}
			if err := os.Chmod(leaf, mode); err != nil {
				t.Fatal(err)
			}
			before, _ := os.Stat(leaf)
			if d, err := OpenInstallDir(leaf, false); err == nil {
				d.Close()
				t.Fatal("unsafe directory was repaired")
			}
			after, _ := os.Stat(leaf)
			if before.Mode() != after.Mode() {
				t.Fatal("unsafe directory was modified")
			}
		})
	}
	root := t.TempDir()
	leaf := filepath.Join(root, "real")
	if err := os.Mkdir(leaf, 0755); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(leaf, 0755); err != nil {
		t.Fatal(err)
	}
	link := filepath.Join(root, "link")
	if err := os.Symlink(leaf, link); err != nil {
		t.Fatal(err)
	}
	if d, err := OpenInstallDir(link, false); err == nil {
		d.Close()
		t.Fatal("installation symlink followed")
	}
	if info, err := os.Stat(leaf); err != nil || info.Mode().Perm() != 0755 {
		t.Fatal("symlink target modified", err)
	}
}
