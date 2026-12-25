import AppKit

enum ProxyCommand: String {
    case on
    case off
    case status
}

struct ProxyCommandResult {
    let output: String
    let succeeded: Bool
}

func runProxyScript(_ command: ProxyCommand, settings: ProxySettings) -> ProxyCommandResult {
    guard let scriptPath = Bundle.main.path(forResource: "proxy", ofType: "sh") else {
        return ProxyCommandResult(output: "proxy.sh is missing from the app bundle", succeeded: false)
    }

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = [scriptPath, command.rawValue]
    process.environment = ProcessInfo.processInfo.environment.merging(settings.scriptEnvironment) { _, configured in configured }
    let outputPipe = Pipe()
    process.standardOutput = outputPipe
    process.standardError = outputPipe

    do {
        try process.run()
    } catch {
        return ProxyCommandResult(output: error.localizedDescription, succeeded: false)
    }

    let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    let output = String(decoding: outputData, as: UTF8.self)
    return ProxyCommandResult(output: output, succeeded: process.terminationStatus == 0)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let refreshIntervalInSeconds: TimeInterval = 5
    private let wifiSettingsURL = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")!
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let toggleItem = NSMenuItem(title: "", action: #selector(toggleProxy), keyEquivalent: "")
    private var isProxyOn = false
    private var settings = ProxySettingsStore.load()
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenuWithTextEditing()
        toggleItem.target = self
        showIcon("power", on: toggleItem)
        let wifiSettingsItem = makeMenuItem(title: "Wi-Fi Settings", symbolName: "wifi", action: #selector(openWifiSettings))
        let settingsItem = makeMenuItem(title: "Settings", symbolName: "gearshape", action: #selector(openSettings), keyEquivalent: ",")
        let quitItem = makeMenuItem(title: "Quit wifi-proxy-setting", symbolName: "xmark.circle", action: #selector(quit), keyEquivalent: "q")
        let menu = NSMenu()
        menu.addItem(toggleItem)
        menu.addItem(wifiSettingsItem)
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        statusItem.menu = menu

        refresh()
        Timer.scheduledTimer(
            timeInterval: refreshIntervalInSeconds,
            target: self,
            selector: #selector(refresh),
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

    @objc private func refresh() {
        let status = runProxyScript(.status, settings: settings).output
        isProxyOn = settings.isActive(inStatus: status)

        statusItem.button?.image = NSImage(
            systemSymbolName: isProxyOn ? "network" : "network.slash",
            accessibilityDescription: isProxyOn ? "Proxy on" : "Proxy off"
        )
        statusItem.button?.toolTip = isProxyOn ? "wifi-proxy-setting: ON (\(settings.summary))" : "wifi-proxy-setting: OFF"
        toggleItem.title = isProxyOn ? "Turn Proxy Off" : "Turn Proxy On"
    }

    @objc private func toggleProxy() {
        changeProxy(isProxyOn ? .off : .on)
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
            settingsWindowController = SettingsWindowController(settings: settings) { [weak self] savedSettings in
                self?.use(savedSettings)
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
    }

    private func use(_ savedSettings: ProxySettings) {
        refresh()
        let wasProxyOn = isProxyOn
        settings = savedSettings

        if wasProxyOn {
            changeProxy(.on)
        } else {
            refresh()
        }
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
