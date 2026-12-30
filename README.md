# MotoRush3D

A 3D first-person multiplayer motorbike riding game built with Godot 4.3.
Multiplayer over WebSocket (LAN host or dedicated server), server-authoritative.

## Features

- Third-person view behind your bike
- SOLO: 3D car traffic (both directions) with headlight flash and horn. HOST / JOIN: empty road for up to 4 riders
- Choose one of 4 bikes before HOST / JOIN; other players see your choice
- First-person handlebar / mirror / dashboard camera
- Touch controls for Android
- LAN multiplayer: 1 host + up to 3 clients (HOST / JOIN buttons)
- Online dedicated server: run the project with `-- --server`, join with `wss://...`
- Client-side prediction + server reconciliation
- Score, distance, crash and respawn (SOLO)

## Requirements

- Godot 4.3
- Android 7+ for APK export

## Run

1. Open `project.godot` in Godot 4.3
2. Confirm `Net` is registered as Autoload
3. Main scene: `res://scenes/main.tscn`
4. Press F5

## LAN multiplayer

1. Device A taps HOST (listens on port 7777)
2. Devices B/C/D enter the host IP (e.g. `192.168.1.5`) and tap JOIN
3. All devices on the same Wi-Fi
4. Everyone picks a bike first; all devices need this same APK version

## Online server (optional, later)

- Same project runs headless: `godot --headless --path . -- --server`
- It listens on `$PORT` (Render sets this automatically)
- Clients join with `wss://your-server.example.com` (https:// is converted automatically)
- `SERVER_URL` in `scripts/net.gd` can hold a default address
- On Render, leave the Health Check Path empty (the default TCP check is enough)

## Export to Android

1. Project -> Export -> Add Android preset
2. Enable the INTERNET permission
3. Set keystore and package name (e.g. `com.mistribikram.motorush3d`)
4. Export the APK and install it on all devices

## License

MIT
