import AppKit

final class SettingsWindowController: NSWindowController {
    private var profiles: ProxyProfiles
    private var editedProfile: ProxyProfile
    private let systemBypassEntries: [String]
    private let onSave: (ProxyProfiles) -> Void
    private let proxyTester = ProxyTester()

    private let profilePopUpButton = NSPopUpButton()
    private let deleteButton = NSButton(title: "Delete", target: nil, action: nil)
    private let nameField = NSTextField()
    private let networkServicePicker: NetworkServicePicker
    private let httpRow: EndpointRow
    private let httpsRow: EndpointRow
    private let bypassField = NSTextField()
    private let automaticCheckbox = NSButton(checkboxWithTitle: "Turn on and off automatically", target: nil, action: nil)
    private let loginCheckbox = NSButton(checkboxWithTitle: "Open at login", target: nil, action: nil)
    private let testButton = NSButton(title: "Test", target: nil, action: nil)

    init(
        profiles: ProxyProfiles,
        availableServices: [String],
        systemBypassEntries: [String],
        onSave: @escaping (ProxyProfiles) -> Void
    ) {
        self.profiles = profiles
        editedProfile = profiles.selected
        self.systemBypassEntries = systemBypassEntries
        self.onSave = onSave
        networkServicePicker = NetworkServicePicker(availableServices: availableServices)
        httpRow = EndpointRow(protocolName: "HTTP", endpoint: profiles.selected.settings.http)
        httpsRow = EndpointRow(protocolName: "HTTPS", endpoint: profiles.selected.settings.https)
        let settingsWindow = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        settingsWindow.title = "wifi-proxy-setting"
        settingsWindow.isReleasedWhenClosed = false
        super.init(window: settingsWindow)

        configureControls()
        show(profiles.selected)
        let contentView = makeContentView()
        settingsWindow.contentView = contentView
        settingsWindow.setContentSize(contentView.fittingSize)
        settingsWindow.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func configureControls() {
        profilePopUpButton.target = self
        profilePopUpButton.action = #selector(editChosenProfile)
        profilePopUpButton.setAccessibilityLabel("Profile")
        deleteButton.target = self
        deleteButton.action = #selector(deleteProfile)
        nameField.placeholderString = "Office"
        nameField.setAccessibilityLabel("Name")
        nameField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        bypassField.placeholderString = "localhost, *.example.com"
        bypassField.toolTip = "Hosts that do not use the proxy"
        bypassField.setAccessibilityLabel("Bypass")
        automaticCheckbox.toolTip = "On when the proxy can be reached, off when it cannot"
        loginCheckbox.state = LoginItem.isEnabled ? .on : .off
        loginCheckbox.isEnabled = LoginItem.isSupported
        testButton.target = self
        testButton.action = #selector(testProxy)
    }

    private func makeContentView() -> NSView {
        let addButton = NSButton(title: "Add", target: self, action: #selector(addProfile))
        let profileControls = NSStackView(views: [profilePopUpButton, addButton, deleteButton])
        let profileGrid = NSGridView(views: [
            [NSTextField(labelWithString: "Profile"), profileControls],
            [NSTextField(labelWithString: "Name"), nameField],
            [NSTextField(labelWithString: "Network"), networkServicePicker.popUpButton],
        ])
        let endpointGrid = NSGridView(views: [
            [NSTextField(labelWithString: "Use for"), NSTextField(labelWithString: "Host"), NSTextField(labelWithString: "Port")],
            httpRow.views,
            httpsRow.views,
        ])
        for grid in [profileGrid, endpointGrid] {
            grid.rowSpacing = 8
            grid.columnSpacing = 12
            grid.rowAlignment = .firstBaseline
        }

        let bypassRow = NSStackView(views: [NSTextField(labelWithString: "Bypass"), bypassField])
        let optionColumn = NSStackView(views: [automaticCheckbox, loginCheckbox])
        optionColumn.orientation = .vertical
        optionColumn.alignment = .leading

        let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancelButton.keyEquivalent = "\u{1b}"
        let saveButton = NSButton(title: "Save", target: self, action: #selector(save))
        saveButton.keyEquivalent = "\r"
        let buttonRow = NSStackView(views: [cancelButton, saveButton])

        let contentView = NSView()
        for section in [profileGrid, endpointGrid, bypassRow, optionColumn, testButton, buttonRow] {
            section.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(section)
        }

        let margin: CGFloat = 20
        NSLayoutConstraint.activate([
            profileGrid.topAnchor.constraint(equalTo: contentView.topAnchor, constant: margin),
            profileGrid.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: margin),
            profileGrid.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -margin),
            endpointGrid.topAnchor.constraint(equalTo: profileGrid.bottomAnchor, constant: margin),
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

    private func show(_ profile: ProxyProfile) {
        editedProfile = profile
        showProfileChoices()
        nameField.stringValue = profile.name
        networkServicePicker.show(profile.settings.networkService)
        httpRow.show(profile.settings.http)
        httpsRow.show(profile.settings.https)
        bypassField.stringValue = BypassList.text(for: profile.settings.bypassEntries ?? systemBypassEntries)
        automaticCheckbox.state = profile.settings.switchesAutomatically ? .on : .off
    }

    private func showProfileChoices() {
        let profileMenu = NSMenu()
        for profile in profiles.all {
            let title = profile.name.isEmpty ? "New profile" : profile.name
            let profileItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            profileItem.representedObject = profile.id
            profileMenu.addItem(profileItem)
        }

        profilePopUpButton.menu = profileMenu
        profilePopUpButton.selectItem(at: profilePopUpButton.indexOfItem(withRepresentedObject: editedProfile.id))
        deleteButton.isEnabled = profiles.all.count > 1
    }

    @objc private func editChosenProfile() {
        guard let chosenID = profilePopUpButton.selectedItem?.representedObject as? UUID else {
            return
        }

        do {
            try keepEnteredProfile()
        } catch {
            showProfileChoices()
            showMessage("Finish this profile first", details: error.localizedDescription, style: .warning)
            return
        }

        if let chosenProfile = profiles.profile(withID: chosenID) {
            show(chosenProfile)
        }
    }

    @objc private func addProfile() {
        do {
            try keepEnteredProfile()
        } catch {
            showMessage("Finish this profile first", details: error.localizedDescription, style: .warning)
            return
        }

        var newSettings = ProxySettings.unconfigured
        newSettings.bypassEntries = editedProfile.settings.bypassEntries ?? systemBypassEntries
        let newProfile = ProxyProfile(name: "", settings: newSettings)
        profiles.add(newProfile)
        show(newProfile)
        window?.makeFirstResponder(nameField)
    }

    @objc private func deleteProfile() {
        profiles.remove(editedProfile.id)
        show(profiles.selected)
    }

    @objc private func cancel() {
        close()
    }

    @objc private func save() {
        do {
            try keepEnteredProfile()
            profiles.keepSeparateBypassLists(systemEntries: systemBypassEntries)
            try LoginItem.setEnabled(loginCheckbox.state == .on)
            try ProxyProfileStore.save(profiles)
            close()
            onSave(profiles)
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

    private func keepEnteredProfile() throws {
        editedProfile.name = try profiles.validatedName(nameField.stringValue, forProfile: editedProfile.id)
        editedProfile.settings = try enteredSettings()
        profiles.update(editedProfile)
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
        let isSystemListUnchanged = editedProfile.settings.bypassEntries == nil && entries == systemBypassEntries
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
