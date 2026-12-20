# VRChat video players

## Symptom

YouTube links fail in every video player. `output_log_*.txt` in
`~/.local/share/Steam/steamapps/compatdata/438100/pfx/drive_c/users/steamuser/AppData/LocalLow/VRChat/VRChat/`
shows:

```
NativeProcess.HasExited: process exited with code 1 ... Tools/yt-dlp.exe
[Video Playback] No URLs found
[AVProVideo] Error: Loading failed. File not found, codec not supported, ...
```

## Cause

VRChat downloads its own pinned `yt-dlp.exe` into `Tools/` and doesn't keep it
current. Once YouTube changes something, that version stops resolving URLs.

Observed 2026-12-12: VRChat's copy was 2026.08.19 and failed with exit code 1.
The nixpkgs yt-dlp 2026.11.23 resolved the same video from the same
connection. The Proton version made no difference, because the failure comes
from yt-dlp and not from playback.

## Fix

Close VRChat. Then replace the exe with the latest upstream release, keep the
old one as a backup, and make the new one read-only:

```sh
T=~/.local/share/Steam/steamapps/compatdata/438100/pfx/drive_c/users/steamuser/AppData/LocalLow/VRChat/VRChat/Tools
cd "$(mktemp -d)"
curl -fLO https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe
curl -fLO https://github.com/yt-dlp/yt-dlp/releases/latest/download/SHA2-256SUMS
grep ' yt-dlp.exe$' SHA2-256SUMS | sha256sum -c -
mv "$T/yt-dlp.exe" "$T/yt-dlp.exe.bak"
install -m 0444 yt-dlp.exe "$T/yt-dlp.exe"
```

Read-only is meant to stop VRChat from putting its pinned copy back. That's
the usual community advice and hasn't been confirmed on this machine. If the
version goes back to the old one after a launch, check the `Tools/` folder.

When it breaks again, repeat the steps above. To undo, move
`yt-dlp.exe.bak` back into place.
