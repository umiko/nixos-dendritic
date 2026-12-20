# Steam VR after a rebuild

## Symptom

A Proton VR game fails to load xrizer after a `nixos-rebuild`.

## Cause

Steam was started before the rebuild and still uses the old glibc, while
xrizer now comes from the new system. The glibc versions don't match.

## Fix

Restart Steam after every rebuild that changes the VR stack or glibc.
