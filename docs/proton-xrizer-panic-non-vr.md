# Non-VR Proton games crash in xrizer

## Symptom

A non-VR game running on Proton exits a few seconds after launch. The
journal (`journalctl --user`) shows:

```
xrizer::clientcore] Creating OpenXR data failed: InstanceCreationFailed(ERROR_RUNTIME_UNAVAILABLE)
xrizer] panicked at src/clientcore.rs:220:38:
called `Option::unwrap()` on a `None` value
  ... vrclient_init_registry
```

## Cause

Proton runs its VR setup (`vrclient_init_registry`) on every launch when
`~/.config/openvr/openvrpaths.vrpath` registers an OpenVR runtime. Here
that runtime is xrizer, and with WiVRn stopped xrizer can't create an
OpenXR instance.

Observed on 2026-12-11: older Proton Experimental builds stopped after
that failure and the game ran normally. Build
`experimental-11.0-20261209` keeps requesting VR interfaces after the
failure, and xrizer 0.6 panics on that request, which kills the game.
Switching the game to Proton stable fixed it.

## Fix

Use one of these:

- In the game's Properties → Compatibility, pick Proton stable instead of
  Experimental. This is likely to stop working once the new VR code
  reaches stable.
- Start WiVRn before launching the game: `systemctl --user start wivrn`.
