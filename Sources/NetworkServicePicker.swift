import AppKit

final class NetworkServicePicker {
    private let automaticTitle = "Automatic"
    private let availableServices: [String]
    let popUpButton = NSPopUpButton()

    var selectedService: String? {
        let isAutomatic = popUpButton.indexOfSelectedItem == 0
        return isAutomatic ? nil : popUpButton.titleOfSelectedItem
    }

    init(availableServices: [String]) {
        self.availableServices = availableServices
        popUpButton.setAccessibilityLabel("Network")
    }

    func show(_ selectedService: String?) {
        popUpButton.removeAllItems()
        popUpButton.addItem(withTitle: automaticTitle)
        popUpButton.menu?.addItem(.separator())
        popUpButton.addItems(withTitles: availableServices)

        guard let selectedService = selectedService else {
            popUpButton.selectItem(at: 0)
            return
        }

        if !availableServices.contains(selectedService) {
            popUpButton.addItem(withTitle: selectedService)
        }

        popUpButton.selectItem(withTitle: selectedService)
    }
}
