# VTOL VR Mod Loader

## Symptom

The Launch button in the Mod Manager (Steam app 3018410) does nothing.
`VTOL VR Mod Loader/Manager/Logs/` shows:

```
Failed to launch VTOL VR
System.NullReferenceException at Mod_Manager.Utilities.Process.StartVtolVr() … Process.cs:line 51
```

## Cause

`StartVtolVr()` runs Steam again with `-applaunch 667970 …` and gets Steam's
path from `steam.First().MainModule.FileName`. The manager is a native .NET
app that Steam runs inside the Steam Linux Runtime container. That container is
nested inside the FHS sandbox of the NixOS Steam package, so the manager sits in
a child user namespace of Steam's. From there `/proc/<steam pid>/maps` returns
`Permission denied` (checked with `nsenter` into the manager's namespaces).
.NET builds `MainModule` from that file, so it comes back null.

## Fix

Start VTOL VR (667970) from Steam directly with the arguments the manager would
add. Set its launch options to:

```
PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1 WINEDLLOVERRIDES="winhttp.dll=n,b" %command% --doorstop-enabled true
```

- `WINEDLLOVERRIDES` makes Wine load the doorstop `winhttp.dll` from the game
  folder instead of its own.
- `--doorstop-enabled true` is required. The manager writes
  `doorstop_config.ini` with `enabled=false`, so without the argument the game
  starts unmodded.
- `PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1` makes the host OpenXR runtime
  (WiVRn) visible inside the container. It's only needed for the OpenXR launch
  entry.

The VR mode comes from the entry chosen in Steam's launch menu. The OpenXR
entry appends `openxr` and talks to WiVRn directly. The default SteamVR mode
goes through xrizer.

The Mod Manager is still used to subscribe to and enable mods. Only its Launch
button is broken.

## Verify

```
grep -i doorstop ~/.local/share/Steam/steamapps/compatdata/667970/pfx/drive_c/users/steamuser/AppData/LocalLow/"Boundless Dynamics, LLC"/VTOLVR/Player.log
```
