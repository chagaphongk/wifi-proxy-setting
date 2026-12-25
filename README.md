# wifi-proxy-setting

A macOS menu bar app that turns the web proxy on and off for the network you are using.

## Build and install

You need:

- a Mac with Apple silicon
- the macOS 27 SDK, which comes with the current Xcode Command Line Tools: `xcode-select --install`

The app is set to run on macOS 12 and later. It has been tested only on macOS 27.

```sh
git clone https://github.com/chagaphongk/wifi-proxy-setting.git
cd wifi-proxy-setting
./build.sh
ditto "build/wifi-proxy-setting.app" "/Applications/wifi-proxy-setting.app"
open "/Applications/wifi-proxy-setting.app"
```

The app has no window or Dock icon. Look for its icon in the menu bar.

To update, run these commands in the project folder. Your settings are kept.

```sh
git pull
./build.sh
pkill -x wifi-proxy-setting
ditto "build/wifi-proxy-setting.app" "/Applications/wifi-proxy-setting.app"
open "/Applications/wifi-proxy-setting.app"
```

## Use

### First setup

1. Click the menu bar icon and choose **Settings**.
2. Tick HTTP, HTTPS or both, and enter the host and port of your proxy. Enter the host name only, without `http://`.
3. Click **Test**. It loads a page from apple.com through the proxy and shows the result. It does not change or save anything.
4. Click **Save**, then choose **Turn Proxy On** from the menu.

### Menu bar icon

| Icon | Meaning |
|---|---|
| Globe | Your proxy is on |
| Globe with a slash | The proxy is off |
| Warning triangle | A proxy is on, but it does not match your settings |

Point at the icon to see the proxy address in use.

### Menu

| Item | What it does |
|---|---|
| Network | Shows the network that the app reads and changes |
| Profile | Switches profile. Shown when you have two or more. |
| Turn Proxy On / Off | Switches the proxy |
| Copy Terminal Commands | Copies `export http_proxy=...` and similar lines. Paste them in a Terminal window. They work only in that window. |
| Wi-Fi Settings | Opens Wi-Fi in System Settings |
| Settings | Opens the app settings |

### Settings

| Setting | What it does |
|---|---|
| Profile, Name | Add, rename, choose or delete a profile |
| Network | **Automatic** follows the network you are using, also while a VPN is connected. Or choose one network. |
| Use for, Host, Port | The proxy for HTTP and for HTTPS. The one you do not tick is turned off when the proxy turns on. |
| Bypass | Hosts that do not use the proxy, separated by commas, for example `localhost, *.example.com` |
| Turn on and off automatically | See below |
| Open at login | Starts the app when you log in (macOS 13 and later) |

### Turn on and off automatically

With this option on, the proxy turns on when every selected host and port accepts a connection, and off when one does not. The app acts only when the network or the result changes, so a manual switch stays until then. It never replaces or turns off a different proxy.

With the network set to Automatic, the app also turns its proxy off on the network you left.

### Profiles

Add, rename and delete profiles in Settings. With two or more, the menu shows a Profile item to switch between them. Editing a profile does not switch to it. If the proxy is on when you switch, the new profile is applied at once.

Settings saved before version 2.0 become a profile named Default.

### Bypass list

Settings shows the list macOS already has. If you change it, the app writes your list to the network each time the proxy turns on. If you leave it as it is, the app does not touch it. With two or more profiles, each keeps its own list and the app always writes it.

### Limits

The app does not support proxies that need a password, SOCKS, PAC files or IPv6 addresses as the host.

## Uninstall

Turn the proxy off, untick **Open at login** in Settings and save. Then run:

```sh
pkill -x wifi-proxy-setting
rm -r "/Applications/wifi-proxy-setting.app"
defaults delete local.wifi-proxy-setting
```

## Development

```sh
tests/run.sh
```

The tests use fake `networksetup`, `route` and `ipconfig` commands, so they never change the real proxy.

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

The feature history is in `ROADMAP.md`.
