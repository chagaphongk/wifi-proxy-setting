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
    private let httpRow: EndpointRow
    private let httpsRow: EndpointRow
    private let automaticCheckbox = NSButton(checkboxWithTitle: "Turn on and off automatically", target: nil, action: nil)
    private let loginCheckbox = NSButton(checkboxWithTitle: "Open at login", target: nil, action: nil)
    private let onSave: (ProxySettings) -> Void

    init(settings: ProxySettings, availableServices: [String], onSave: @escaping (ProxySettings) -> Void) {
        networkServicePicker = NetworkServicePicker(
            availableServices: availableServices,
            selectedService: settings.networkService
        )
        httpRow = EndpointRow(protocolName: "HTTP", endpoint: settings.http)
        httpsRow = EndpointRow(protocolName: "HTTPS", endpoint: settings.https)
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

        let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancelButton.keyEquivalent = "\u{1b}"
        let saveButton = NSButton(title: "Save", target: self, action: #selector(save))
        saveButton.keyEquivalent = "\r"
        let buttonRow = NSStackView(views: [cancelButton, saveButton])

        let optionColumn = NSStackView(views: [automaticCheckbox, loginCheckbox])
        optionColumn.orientation = .vertical
        optionColumn.alignment = .leading

        let contentView = NSView()
        for section in [networkRow, endpointGrid, optionColumn, buttonRow] {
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
            optionColumn.topAnchor.constraint(equalTo: endpointGrid.bottomAnchor, constant: margin),
            optionColumn.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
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
            guard httpRow.isSelected || httpsRow.isSelected else {
                throw ProxySettingsError.noProtocolSelected
            }

            let settings = ProxySettings(
                networkService: networkServicePicker.selectedService,
                switchesAutomatically: automaticCheckbox.state == .on,
                http: try httpRow.endpoint(),
                https: try httpsRow.endpoint()
            )
            try LoginItem.setEnabled(loginCheckbox.state == .on)
            try ProxySettingsStore.save(settings)
            close()
            onSave(settings)
        } catch {
            showSaveFailure(error)
        }
    }

    private func showSaveFailure(_ error: Error) {
        guard let window = window else {
            return
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Could not save the settings"
        alert.informativeText = error.localizedDescription
        alert.beginSheetModal(for: window)
    }
}
