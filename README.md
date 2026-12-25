# wifi-proxy-setting

A macOS menu bar app that turns the web proxy on and off for the active network service.

- `Sources/main.swift`: menu bar icon and menu
- `Sources/SettingsWindowController.swift`: the Settings window
- `Sources/ProxySettings.swift`: host, port and protocol choice, input checks and saving. The example defaults (`proxy.example.com:8080`) are set here. Enter your own proxy in Settings before you turn it on.
- `Resources/proxy.sh`: reads and changes the proxy with `networksetup`. The app passes the saved settings in `WIFI_PROXY_*` variables. Without them the script uses the same defaults.
- `build.sh`: builds an Apple silicon (arm64) app into `build/wifi-proxy-setting.app`

## Build and install

Building needs the macOS 27 SDK. The app runs on macOS 12 and later.

```sh
./build.sh
osascript -e 'quit app "wifi-proxy-setting"'
ditto "build/wifi-proxy-setting.app" "/Applications/wifi-proxy-setting.app"
open "/Applications/wifi-proxy-setting.app"
```
