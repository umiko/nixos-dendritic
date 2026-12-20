# Proton prefix mixing

## Symptom

A Proton game crashes on startup or while loading, and the crashes keep
happening after you switch back to the Proton version that used to work.

Seen with VRChat (app 438100) in `~/.local/share/Steam/logs/console-linux.txt`:

- `wine: Call from ... to unimplemented function winegstreamer.dll.winegstreamer_create_color_converter, aborting`.
  This happened while joining a world.
- `wine client error:0: version mismatch 931/864`. This happened on the
  first launch after switching Proton versions.

## Cause

The game had been run with a newer Proton (proton-rtsp-11) and was then
switched back to an older one (GE-Proton10-33-rtsp). Proton doesn't remove DLLs
when you downgrade, so the prefix kept the Proton 11-only DLLs (e.g.
`iyuv_32.dll`, `windows.ui.xaml.dll`) as symlinks into the Proton 11 install.
These DLLs call exports that the older Proton's `winegstreamer.dll` doesn't
have, so Wine aborts.

The version mismatch happens when a wineserver from the other Proton version
is still running.

To find leftover DLLs, look for prefix DLLs that link into a Proton other than
the one the game is set to use:

```sh
find ~/.local/share/Steam/steamapps/compatdata/<appid>/pfx/drive_c/windows/system32 \
  -type l -lname '*compatibilitytools.d/*' ! -lname '*<current-proton>*'
```

## Fix

Rebuild the prefix on a single Proton version, and keep the game's registry
settings.

1. Quit the game and make sure no `wineserver` is still running.
2. Save the game's registry key from the prefix. The key is in `pfx/user.reg`,
   and VRChat's is `[Software\\VRChat\\VRChat]`:
   ```sh
   awk '/^\[/{p=($0 ~ /^\[Software\\\\VRChat\\\\VRChat\]/)} p' pfx/user.reg > settings.reg
   ```
3. Move `compatdata/<appid>` to `compatdata/<appid>.bak`.
4. Launch the game once so Steam creates a fresh prefix, then quit it.
5. With the game closed, replace that key in the new `user.reg` with the saved
   one:
   ```sh
   cp user.reg user.reg.fresh
   awk '/^\[/{p=($0 ~ /^\[Software\\\\VRChat\\\\VRChat\]/)} !p' user.reg.fresh > user.reg
   cat settings.reg >> user.reg
   ```
6. Delete the `.bak` folder once the game has been stable for a while.

To try a different Proton version later, move the prefix aside first rather
than switching versions on the same prefix.
