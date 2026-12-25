import AppKit

final class EndpointRow: NSObject {
    private let protocolName: String
    private let savedEndpoint: ProxyEndpoint
    fileprivate let selectionCheckbox: NSButton
    fileprivate let hostField = NSTextField()
    fileprivate let portField = NSTextField()

    var isSelected: Bool { selectionCheckbox.state == .on }
    var views: [NSView] { [selectionCheckbox, hostField, portField] }

    init(protocolName: String, endpoint: ProxyEndpoint) {
        self.protocolName = protocolName
        savedEndpoint = endpoint
        selectionCheckbox = NSButton(checkboxWithTitle: protocolName, target: nil, action: nil)
        super.init()

        selectionCheckbox.state = endpoint.isSelected ? .on : .off
        selectionCheckbox.target = self
        selectionCheckbox.action = #selector(updateFieldAvailability)
        hostField.stringValue = endpoint.host
        hostField.placeholderString = "proxy.example.com"
        hostField.setAccessibilityLabel("\(protocolName) host")
        hostField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        portField.stringValue = String(endpoint.port)
        portField.placeholderString = "8080"
        portField.setAccessibilityLabel("\(protocolName) port")
        portField.widthAnchor.constraint(equalToConstant: 70).isActive = true
        updateFieldAvailability()
    }

    func endpoint() throws -> ProxyEndpoint {
        do {
            return try ProxyEndpoint.parse(
                protocolName: protocolName,
                isSelected: isSelected,
                hostText: hostField.stringValue,
                portText: portField.stringValue
            )
        } catch where !isSelected {
            return ProxyEndpoint(isSelected: false, host: savedEndpoint.host, port: savedEndpoint.port)
        }
    }

    @objc private func updateFieldAvailability() {
        hostField.isEnabled = isSelected
        portField.isEnabled = isSelected
    }
}

final class NetworkServicePicker {
    private let automaticTitle = "Automatic"
    let popUpButton = NSPopUpButton()

    var selectedService: String? {
        let isAutomatic = popUpButton.indexOfSelectedItem == 0
        return isAutomatic ? nil : popUpButton.titleOfSelectedItem
    }

    init(availableServices: [String], selectedService: String?) {
        popUpButton.setAccessibilityLabel("Network")
        popUpButton.addItem(withTitle: automaticTitle)
        popUpButton.menu?.addItem(.separator())
        popUpButton.addItems(withTitles: availableServices)

        guard let selectedService = selectedService else {
            return
        }

        if !availableServices.contains(selectedService) {
            popUpButton.addItem(withTitle: selectedService)
        }

        popUpButton.selectItem(withTitle: selectedService)
    }
}

final class SettingsWindowController: NSWindowController {
    private let networkServicePicker: NetworkServicePicker
    private let currentSettings: ProxySettings
    private let systemBypassEntries: [String]
    private let bypassField = NSTextField()
    private let testButton = NSButton(title: "Test", target: nil, action: nil)
    private let proxyTester = ProxyTester()
    private let httpRow: EndpointRow
    private let httpsRow: EndpointRow
    private let automaticCheckbox = NSButton(checkboxWithTitle: "Turn on and off automatically", target: nil, action: nil)
    private let loginCheckbox = NSButton(checkboxWithTitle: "Open at login", target: nil, action: nil)
    private let onSave: (ProxySettings) -> Void

    init(
        settings: ProxySettings,
        availableServices: [String],
        systemBypassEntries: [String],
        onSave: @escaping (ProxySettings) -> Void
    ) {
        currentSettings = settings
        self.systemBypassEntries = systemBypassEntries
        networkServicePicker = NetworkServicePicker(
            availableServices: availableServices,
            selectedService: settings.networkService
        )
        httpRow = EndpointRow(protocolName: "HTTP", endpoint: settings.http)
        httpsRow = EndpointRow(protocolName: "HTTPS", endpoint: settings.https)
        bypassField.stringValue = BypassList.text(for: settings.bypassEntries ?? systemBypassEntries)
        bypassField.placeholderString = "localhost, *.example.com"
        bypassField.toolTip = "Hosts that do not use the proxy"
        bypassField.setAccessibilityLabel("Bypass")
        automaticCheckbox.state = settings.switchesAutomatically ? .on : .off
        automaticCheckbox.toolTip = "On when the proxy can be reached, off when it cannot"
        loginCheckbox.state = LoginItem.isEnabled ? .on : .off
        loginCheckbox.isEnabled = LoginItem.isSupported
        self.onSave = onSave
        let settingsWindow = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        settingsWindow.title = "wifi-proxy-setting"
        settingsWindow.isReleasedWhenClosed = false
        super.init(window: settingsWindow)

        let contentView = makeContentView()
        settingsWindow.contentView = contentView
        settingsWindow.setContentSize(contentView.fittingSize)
        settingsWindow.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func makeContentView() -> NSView {
        let networkRow = NSStackView(views: [NSTextField(labelWithString: "Network"), networkServicePicker.popUpButton])
        let endpointGrid = NSGridView(views: [
            [NSTextField(labelWithString: "Use for"), NSTextField(labelWithString: "Host"), NSTextField(labelWithString: "Port")],
            httpRow.views,
            httpsRow.views,
        ])
        endpointGrid.rowSpacing = 8
        endpointGrid.columnSpacing = 12
        endpointGrid.rowAlignment = .firstBaseline

        let bypassRow = NSStackView(views: [NSTextField(labelWithString: "Bypass"), bypassField])

        testButton.target = self
        testButton.action = #selector(testProxy)
        let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancelButton.keyEquivalent = "\u{1b}"
        let saveButton = NSButton(title: "Save", target: self, action: #selector(save))
        saveButton.keyEquivalent = "\r"
        let buttonRow = NSStackView(views: [cancelButton, saveButton])

        let optionColumn = NSStackView(views: [automaticCheckbox, loginCheckbox])
        optionColumn.orientation = .vertical
        optionColumn.alignment = .leading

        let contentView = NSView()
        for section in [networkRow, endpointGrid, bypassRow, optionColumn, testButton, buttonRow] {
            section.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(section)
        }

        let margin: CGFloat = 20
        NSLayoutConstraint.activate([
            networkRow.topAnchor.constraint(equalTo: contentView.topAnchor, constant: margin),
            networkRow.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
            networkRow.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -margin),
            endpointGrid.topAnchor.constraint(equalTo: networkRow.bottomAnchor, constant: margin),
            endpointGrid.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
            endpointGrid.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -margin),
            bypassRow.topAnchor.constraint(equalTo: endpointGrid.bottomAnchor, constant: margin),
            bypassRow.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
            bypassRow.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -margin),
            optionColumn.topAnchor.constraint(equalTo: bypassRow.bottomAnchor, constant: margin),
            optionColumn.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
            testButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
            testButton.centerYAnchor.constraint(equalTo: buttonRow.centerYAnchor),
            buttonRow.topAnchor.constraint(equalTo: optionColumn.bottomAnchor, constant: margin),
            buttonRow.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -margin),
            buttonRow.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -margin),
        ])
        return contentView
    }

    @objc private func cancel() {
        close()
    }

    @objc private func save() {
        do {
            let settings = try enteredSettings()
            try LoginItem.setEnabled(loginCheckbox.state == .on)
            try ProxySettingsStore.save(settings)
            close()
            onSave(settings)
        } catch {
            showMessage("Could not save the settings", details: error.localizedDescription, style: .warning)
        }
    }

    @objc private func testProxy() {
        let settings: ProxySettings
        do {
            settings = try enteredSettings()
        } catch {
            showMessage("Could not test the proxy", details: error.localizedDescription, style: .warning)
            return
        }

        testButton.isEnabled = false
        testButton.title = "Testing"
        proxyTester.test(settings) { [weak self] results in
            self?.testButton.isEnabled = true
            self?.testButton.title = "Test"
            self?.showMessage("Test result", details: results.joined(separator: "\n"), style: .informational)
        }
    }

    private func enteredSettings() throws -> ProxySettings {
        guard httpRow.isSelected || httpsRow.isSelected else {
            throw ProxySettingsError.noProtocolSelected
        }

        return ProxySettings(
            networkService: networkServicePicker.selectedService,
            switchesAutomatically: automaticCheckbox.state == .on,
            bypassEntries: try enteredBypassEntries(),
            http: try httpRow.endpoint(),
            https: try httpsRow.endpoint()
        )
    }

    private func enteredBypassEntries() throws -> [String]? {
        let entries = BypassList.entries(in: bypassField.stringValue)
        let isSystemListUnchanged = currentSettings.bypassEntries == nil && entries == systemBypassEntries
        if isSystemListUnchanged {
            return nil
        }

        return try BypassList.validated(entries)
    }

    private func showMessage(_ message: String, details: String, style: NSAlert.Style) {
        guard let window = window, window.isVisible else {
            return
        }

        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = message
        alert.informativeText = details
        alert.beginSheetModal(for: window)
    }
}
