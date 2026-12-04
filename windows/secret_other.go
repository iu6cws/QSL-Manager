//go:build !windows

package main

// On non-Windows builds (used only for testing) secrets are stored as-is in a 0600 file.
func protect(data []byte) ([]byte, error)   { return data, nil }
func unprotect(data []byte) ([]byte, error) { return data, nil }
