package main

import "testing"

func TestNewerVersion(t *testing.T) {
	cases := []struct {
		a, b string
		want bool
	}{{"1.2.0", "1.1.0", true}, {"1.1.0", "1.2.0", false}, {"1.10.0", "1.9.9", true}, {"v1.2", "1.2.0", false}, {"1.2.1", "1.2", true}}
	for _, c := range cases {
		if got := newerVersion(c.a, c.b); got != c.want {
			t.Errorf("%s > %s: got %v", c.a, c.b, got)
		}
	}
	if m := winAssetVersion.FindStringSubmatch("QSLManager-1.1.0-Windows-x64.zip"); m == nil || m[1] != "1.1.0" {
		t.Fatal(m)
	}
}
