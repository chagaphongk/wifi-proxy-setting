extension ProxySettings {
    func terminalCommands(bypassEntries: [String]) -> String {
        var commands: [String] = []
        if http.isSelected {
            commands.append("export http_proxy=http://\(http.address)")
        }

        if https.isSelected {
            commands.append("export https_proxy=http://\(https.address)")
        }

        if !bypassEntries.isEmpty {
            let commandLineEntries = bypassEntries.map { $0.hasPrefix("*.") ? String($0.dropFirst()) : $0 }
            commands.append("export no_proxy='\(commandLineEntries.joined(separator: ","))'")
        }

        return commands.joined(separator: "\n") + "\n"
    }
}
