import AppKit

final class EndpointRow: NSObject {
    private let protocolName: String
    private var savedEndpoint: ProxyEndpoint
    let selectionCheckbox: NSButton
    let hostField = NSTextField()
    let portField = NSTextField()

    var isSelected: Bool { selectionCheckbox.state == .on }
    var views: [NSView] { [selectionCheckbox, hostField, portField] }

    init(protocolName: String, endpoint: ProxyEndpoint) {
        self.protocolName = protocolName
        savedEndpoint = endpoint
        selectionCheckbox = NSButton(checkboxWithTitle: protocolName, target: nil, action: nil)
        super.init()

        selectionCheckbox.target = self
        selectionCheckbox.action = #selector(updateFieldAvailability)
        hostField.placeholderString = "proxy.example.com"
        hostField.setAccessibilityLabel("\(protocolName) host")
        hostField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        portField.placeholderString = "8080"
        portField.setAccessibilityLabel("\(protocolName) port")
        portField.widthAnchor.constraint(equalToConstant: 70).isActive = true
        show(endpoint)
    }

    func show(_ endpoint: ProxyEndpoint) {
        savedEndpoint = endpoint
        selectionCheckbox.state = endpoint.isSelected ? .on : .off
        hostField.stringValue = endpoint.host
        portField.stringValue = String(endpoint.port)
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
