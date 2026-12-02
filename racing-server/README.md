# TALHA RACING SERVER (work in progress)

Android app that runs the Extreme Racing 3D multiplayer server on your own phone.

## What exists and what is verified

| Part | Status |
|---|---|
| Node reference server, 4-player cap (`MAX_PLAYERS=4`) | Protocol test passes (24/24) on the build machine |
| Kotlin server (`engine/RoomEngine.kt`, `engine/RacingServer.kt`) | Written. NOT compiled, NOT run. Unit tests written, not run |
| Foreground service + dashboard | Written. NOT compiled, NOT run |
| Public internet tunnel | NOT built yet. Dashboard says "NOT CONNECTED" |
| Game changes (address presets, reconnect) | NOT done yet |
| GitHub Actions build | Written, never executed |

## Build (GitHub Actions)
1. Push the whole `ExtremeRacing3D` folder to your GitHub repo (the `racing-server/` folder goes inside it).
2. Actions tab -> "Racing Server Build" -> Run workflow (it also runs on every push touching `racing-server/`).
3. Open the finished run -> Artifacts -> `TalhaRacingServer-debug-apk`.
4. If it fails, open the failing step and send me the log.

## Test the Kotlin server from Termux (once installed and started)
```
pkg install nodejs
cd ExtremeRacing3D/server && npm install
node test/protocol_test.js ws://127.0.0.1:8080 4
curl http://127.0.0.1:8080/health
```
