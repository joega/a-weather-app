package main

import "testing"

func TestRenderingRequiresAcceptedGeometryAndUnsuppressedDrawing(t *testing.T) {
	native := object{"performance": object{"geometry_accepted": 3.}, "draw_calls": 2., "gpu_suppression": ""}
	if !renderingObserved(native) {
		t.Fatal("native performance envelope did not establish actual rendering")
	}
	for _, patch := range []object{
		{"performance": nil},
		{"performance": object{"geometry_accepted": 0.}},
		{"draw_calls": 0.},
		{"gpu_suppression": "context_unavailable"},
	} {
		changed := object{}
		for key, value := range native {
			changed[key] = value
		}
		for key, value := range patch {
			changed[key] = value
		}
		if renderingObserved(changed) {
			t.Fatal("incomplete or suppressed rendering passed", changed)
		}
	}
}
