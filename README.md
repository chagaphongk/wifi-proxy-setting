# wifi-proxy-setting

A macOS menu bar app that turns the web proxy on and off for the active network service.

- `Sources/main.swift`: menu bar icon and menu
- `Sources/ProxyScript.swift`: runs `proxy.sh`
- `Sources/ProxyStatus.swift`: reads the script output and decides whether the proxy is off, on, or a different one
- `Sources/LoginItem.swift`: the "Open at login" option (macOS 13 and later)
- `Sources/SettingsWindowController.swift`: the Settings window
- `Sources/ProxySettings.swift`: network, host, port and protocol choice, input checks and saving. There is no default host: the first "Turn Proxy On" opens Settings.
- `Resources/proxy.sh`: reads and changes the proxy with `networksetup`. The app passes the saved settings in `WIFI_PROXY_*` variables. With no network chosen, it uses the default route, then the first connected network, then Wi-Fi.
- `build.sh`: builds an Apple silicon (arm64) app into `build/wifi-proxy-setting.app`

## Test

```sh
tests/run.sh
```

The tests use fake `networksetup`, `route` and `ipconfig` commands, so they never change the real proxy.

Planned work is in `ROADMAP.md`.

## Build and install

Building needs the macOS 27 SDK. The app runs on macOS 12 and later.

```sh
./build.sh
osascript -e 'quit app "wifi-proxy-setting"'
ditto "build/wifi-proxy-setting.app" "/Applications/wifi-proxy-setting.app"
open "/Applications/wifi-proxy-setting.app"
```
