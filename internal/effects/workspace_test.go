package effects

import "testing"

func TestTypedWorkspaceFullscreenPolicy(t *testing.T) {
	for _, active := range []object{
		{"type": "normal", "address": "1", "id": 1.},
		{"type": "normal", "address": "weather-review"},
	} {
		monitor := object{"id": 0., "name": "DP-1", "disabled": false, "dpmsStatus": true,
			"activeWorkspace": active, "specialWorkspace": object{"type": "", "address": ""}}
		client := object{"monitor": 0., "mapped": true, "hidden": false, "pinned": false,
			"workspace": active, "fullscreen": 0.}
		check := func(want string) {
			t.Helper()
			if got := policyMetadataDecision([]any{monitor}, []any{client}, "DP-1"); got != want {
				t.Fatalf("active=%v client=%v: got %s, want %s", active, client, got, want)
			}
		}
		check("none")
		client["fullscreen"] = 2.
		check("fullscreen")
		client["workspace"] = object{"type": "normal", "address": "elsewhere"}
		check("none")
		client["pinned"] = true
		check("fullscreen")
		client["pinned"] = false
		monitor["specialWorkspace"] = object{"type": "special", "address": "scratchpad"}
		client["workspace"] = monitor["specialWorkspace"]
		check("fullscreen")
		client["workspace"] = object{"type": "unexpected", "address": "scratchpad"}
		check("invalid_metadata")
	}
}
