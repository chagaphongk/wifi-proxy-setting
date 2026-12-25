import AppKit

final class EndpointRow: NSObject {
    private let protocolName: String
    private let savedEndpoint: ProxyEndpoint
    fileprivate let selectionCheckbox: NSButton
    fileprivate let hostField = NSTextField()
    fileprivate let portField = NSTextField()

    var isSelected: Bool { selectionCheckbox.state == .on }
    var views: [NSView] { [selectionCheckbox, hostField, portField] }

    init(protocolName: String, endpoint: ProxyEndpoint, defaultEndpoint: ProxyEndpoint) {
        self.protocolName = protocolName
        savedEndpoint = endpoint
        selectionCheckbox = NSButton(checkboxWithTitle: protocolName, target: nil, action: nil)
        super.init()

        selectionCheckbox.state = endpoint.isSelected ? .on : .off
        selectionCheckbox.target = self
        selectionCheckbox.action = #selector(updateFieldAvailability)
        hostField.stringValue = endpoint.host
        hostField.placeholderString = defaultEndpoint.host
        hostField.setAccessibilityLabel("\(protocolName) host")
        hostField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        portField.stringValue = String(endpoint.port)
        portField.placeholderString = String(defaultEndpoint.port)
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

final class SettingsWindowController: NSWindowController {
    private let httpRow: EndpointRow
    private let httpsRow: EndpointRow
    private let onSave: (ProxySettings) -> Void

    init(settings: ProxySettings, onSave: @escaping (ProxySettings) -> Void) {
        let defaults = ProxySettings.exampleDefaults
        httpRow = EndpointRow(protocolName: "HTTP", endpoint: settings.http, defaultEndpoint: defaults.http)
        httpsRow = EndpointRow(protocolName: "HTTPS", endpoint: settings.https, defaultEndpoint: defaults.https)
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

        let contentView = NSView()
        for section in [endpointGrid, buttonRow] {
            section.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(section)
        }

        let margin: CGFloat = 20
        NSLayoutConstraint.activate([
            endpointGrid.topAnchor.constraint(equalTo: contentView.topAnchor, constant: margin),
            endpointGrid.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
            endpointGrid.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -margin),
            buttonRow.topAnchor.constraint(equalTo: endpointGrid.bottomAnchor, constant: margin),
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

            let settings = ProxySettings(http: try httpRow.endpoint(), https: try httpsRow.endpoint())
            try ProxySettingsStore.save(settings)
            close()
            onSave(settings)
        } catch {
            showInvalidInput(error)
        }
    }

    private func showInvalidInput(_ error: Error) {
        guard let window = window else {
            return
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Check the proxy settings"
        alert.informativeText = error.localizedDescription
        alert.beginSheetModal(for: window)
    }
}
