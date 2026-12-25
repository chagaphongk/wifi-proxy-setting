import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let refreshIntervalInSeconds: TimeInterval = 5
    private let wifiSettingsURL = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")!
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let toggleItem = NSMenuItem(title: "", action: #selector(toggleProxy), keyEquivalent: "")
    private let networkItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var status = ProxyStatus(scriptOutput: "")
    private var proxyState = ProxyState.off
    private var settings = ProxySettingsStore.load()
    private var settingsWindowController: SettingsWindowController?
    private var automaticSwitch = AutomaticSwitch()
    private var networkMoveTracker = NetworkMoveTracker()
    private lazy var reachabilityMonitor = ReachabilityMonitor { [weak self] isProxyReachable in
        self?.switchAutomatically(isProxyReachable: isProxyReachable)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenuWithTextEditing()
        toggleItem.target = self
        showIcon("power", on: toggleItem)
        showIcon("cable.connector", on: networkItem)
        let copyCommandsItem = makeMenuItem(title: "Copy Terminal Commands", symbolName: "terminal", action: #selector(copyTerminalCommands))
        let wifiSettingsItem = makeMenuItem(title: "Wi-Fi Settings", symbolName: "wifi", action: #selector(openWifiSettings))
        let settingsItem = makeMenuItem(title: "Settings", symbolName: "gearshape", action: #selector(openSettings), keyEquivalent: ",")
        let quitItem = makeMenuItem(title: "Quit wifi-proxy-setting", symbolName: "xmark.circle", action: #selector(quit), keyEquivalent: "q")
        let menu = NSMenu()
        menu.addItem(networkItem)
        menu.addItem(toggleItem)
        menu.addItem(copyCommandsItem)
        menu.addItem(wifiSettingsItem)
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        statusItem.menu = menu

        refresh()
        restartAutomaticSwitch()
        Timer.scheduledTimer(
            timeInterval: refreshIntervalInSeconds,
            target: self,
            selector: #selector(refreshPeriodically),
            userInfo: nil,
            repeats: true
        )
    }

    private func makeMenuItem(title: String, symbolName: String, action: Selector, keyEquivalent: String = "") -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        menuItem.target = self
        showIcon(symbolName, on: menuItem)
        return menuItem
    }

    private func showIcon(_ symbolName: String, on menuItem: NSMenuItem) {
        menuItem.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)

        if #available(macOS 27.0, *) {
            menuItem.preferredImageVisibility = .visible
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func currentStatus(for settings: ProxySettings) -> ProxyStatus {
        ProxyStatus(scriptOutput: runProxyScript(.status, settings: settings).output)
    }

    @objc private func refreshPeriodically() {
        refresh()
        turnOffProxyLeftBehind()
    }

    private func refresh() {
        status = currentStatus(for: settings)
        proxyState = status.state(for: settings)
        networkItem.title = "Network: \(status.networkService)"

        switch proxyState {
        case .off:
            show(symbolName: "network.slash", description: "Proxy off", toolTip: "OFF", toggleTitle: "Turn Proxy On")

        case .on:
            show(symbolName: "network", description: "Proxy on", toolTip: "ON (\(settings.summary))", toggleTitle: "Turn Proxy Off")

        case .differentProxy(let addresses):
            show(
                symbolName: "exclamationmark.triangle",
                description: "Different proxy on",
                toolTip: "a different proxy is on (\(addresses))",
                toggleTitle: "Turn Proxy On"
            )
        }
    }

    private func show(symbolName: String, description: String, toolTip: String, toggleTitle: String) {
        statusItem.button?.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: description)
        statusItem.button?.toolTip = "wifi-proxy-setting: \(toolTip)"
        toggleItem.title = toggleTitle
    }

    private func turnOffProxyLeftBehind() {
        let followsConnectedNetwork = settings.networkService == nil && status.isNetworkConnected
        guard
            followsConnectedNetwork,
            let serviceLeftBehind = networkMoveTracker.serviceLeftBehind(afterSeeing: status.networkService)
        else {
            return
        }

        var settingsLeftBehind = settings
        settingsLeftBehind.networkService = serviceLeftBehind
        if currentStatus(for: settingsLeftBehind).state(for: settings) == .on {
            _ = runProxyScript(.off, settings: settingsLeftBehind)
        }
    }

    private func restartAutomaticSwitch() {
        automaticSwitch = AutomaticSwitch()

        if settings.switchesAutomatically && settings.isConfigured {
            reachabilityMonitor.start(endpoints: settings.selectedEndpoints)
        } else {
            reachabilityMonitor.stop()
        }
    }

    private func switchAutomatically(isProxyReachable: Bool) {
        refresh()
        let situation = NetworkSituation(networkService: status.networkService, isProxyReachable: isProxyReachable)

        if let command = automaticSwitch.command(for: situation, currentState: proxyState) {
            changeProxy(command)
        }
    }

    @objc private func toggleProxy() {
        if proxyState == .on {
            changeProxy(.off)
            return
        }

        if !settings.isConfigured {
            openSettings()
            return
        }

        changeProxy(.on)
    }

    private func changeProxy(_ command: ProxyCommand) {
        let result = runProxyScript(command, settings: settings)
        refresh()

        if !result.succeeded {
            showFailure(result.output)
        }
    }

    @objc private func openSettings() {
        let isSettingsWindowOpen = settingsWindowController?.window?.isVisible ?? false
        if !isSettingsWindowOpen {
            settingsWindowController = SettingsWindowController(
                settings: settings,
                availableServices: availableNetworkServices(),
                systemBypassEntries: systemBypassEntries()
            ) { [weak self] savedSettings in
                self?.use(savedSettings)
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
    }

    private func use(_ savedSettings: ProxySettings) {
        apply(savedSettings)
        networkMoveTracker = NetworkMoveTracker()
        restartAutomaticSwitch()
    }

    private func apply(_ savedSettings: ProxySettings) {
        refresh()
        let previousSettings = settings
        let wasProxyOn = proxyState == .on
        settings = savedSettings

        guard wasProxyOn else {
            refresh()
            return
        }

        let didNetworkChange = previousSettings.networkService != savedSettings.networkService
        if didNetworkChange {
            let result = runProxyScript(.off, settings: previousSettings)
            if !result.succeeded {
                showFailure(result.output)
            }
        }

        changeProxy(.on)
    }

    private func availableNetworkServices() -> [String] {
        outputLines(of: .services)
    }

    private func systemBypassEntries() -> [String] {
        outputLines(of: .bypass)
    }

    private func outputLines(of command: ProxyCommand) -> [String] {
        let result = runProxyScript(command, settings: settings)
        guard result.succeeded else {
            return []
        }

        return result.output.split(separator: "\n").map(String.init)
    }

    private func makeMainMenuWithTextEditing() -> NSMenu {
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editMenuItem = NSMenuItem()
        editMenuItem.submenu = editMenu
        let mainMenu = NSMenu()
        mainMenu.addItem(NSMenuItem())
        mainMenu.addItem(editMenuItem)
        return mainMenu
    }

    @objc private func copyTerminalCommands() {
        if !settings.isConfigured {
            openSettings()
            return
        }

        let bypassEntries = settings.bypassEntries ?? systemBypassEntries()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(settings.terminalCommands(bypassEntries: bypassEntries), forType: .string)
    }

    @objc private func openWifiSettings() {
        NSWorkspace.shared.open(wifiSettingsURL)
    }

    private func showFailure(_ details: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Could not change the proxy"
        alert.informativeText = details
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.accessory)
application.run()
