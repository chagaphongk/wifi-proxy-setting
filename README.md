# wifi-proxy-setting

A macOS menu bar app that turns the web proxy on and off for the active network service.

- `Sources/main.swift`: menu bar icon and menu
- `Sources/ProxyScript.swift`: runs `proxy.sh`
- `Sources/ProxyStatus.swift`: reads the script output and decides whether the proxy is off, on, or a different one
- `Sources/AutomaticSwitch.swift`: decides when to turn the proxy on or off automatically, and when a network was left behind
- `Sources/ReachabilityMonitor.swift`: tries a direct connection to the proxy on every network change and every 30 seconds
- `Sources/ProxyTester.swift`: the Test button. It loads a page from apple.com through the proxy.
- `Sources/BypassList.swift`: reads and checks the hosts that do not use the proxy
- `Sources/TerminalCommands.swift`: the `export` lines that "Copy Terminal Commands" puts on the clipboard
- `Sources/LoginItem.swift`: the "Open at login" option (macOS 13 and later)
- `Sources/SettingsWindowController.swift`, `EndpointRow.swift`, `NetworkServicePicker.swift`: the Settings window
- `Sources/ProxyProfiles.swift`: the list of profiles, which one is in use, and saving
- `Sources/ProxySettings.swift`: network, host, port and protocol choice, and input checks. There is no default host: the first "Turn Proxy On" opens Settings.
- `Resources/proxy.sh`: reads and changes the proxy with `networksetup`. The app passes the saved settings in `WIFI_PROXY_*` variables. With no network chosen, it uses the default route, then the first connected network, then Wi-Fi.
- `build.sh`: builds an Apple silicon (arm64) app into `build/wifi-proxy-setting.app`

## Turn on and off automatically

With this option on, the proxy turns on when every selected host and port accepts a connection, and off when one does not. The app acts only when the network or the result changes, so a manual switch stays until then. It never replaces or turns off a different proxy.

With the network set to Automatic, the app also turns its proxy off on the network you left.

## Profiles

Add, rename and delete profiles in Settings. With two or more, the menu shows a Profile item to switch between them. Editing a profile does not switch to it. If the proxy is on when you switch, the new profile is applied at once.

Settings saved before version 2.0 become a profile named Default.

## Bypass list

Settings shows the list macOS already has. If you change it, the app writes your list to the network each time the proxy turns on. If you leave it as it is, the app does not touch it. With two or more profiles, each keeps its own list and the app always writes it.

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
