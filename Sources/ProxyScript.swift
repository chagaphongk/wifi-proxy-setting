import Foundation

enum ProxyCommand: String {
    case on
    case off
    case status
    case services
    case bypass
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
