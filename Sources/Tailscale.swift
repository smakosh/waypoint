import AppKit

struct Tailscale: Sendable {
    private enum Failure: Error { case commandFailed }
    let executable: URL

    @MainActor static var app: URL? {
        let ids = ["io.tailscale.ipn.macsys", "io.tailscale.ipn.macos"]
        return ids.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }

    @MainActor static func installed() -> Tailscale? {
        let manager = FileManager.default
        let apps = [
            URL(filePath: "/Applications/Tailscale.app"),
            manager.homeDirectoryForCurrentUser.appending(path: "Applications/Tailscale.app"), app,
        ]
        let binaries =
            apps.compactMap { $0?.appending(path: "Contents/MacOS/Tailscale") }
            + [URL(filePath: "/opt/homebrew/bin/tailscale"), URL(filePath: "/usr/local/bin/tailscale")]
        guard let executable = binaries.first(where: { manager.isExecutableFile(atPath: $0.path) }) else { return nil }
        return Tailscale(executable: executable)
    }

    func status() async -> Tailnet {
        do {
            var network = try Tailnet.decode(await run(["status", "--json"]))
            if network.gate == .ready, network.selected == nil {
                network.checkPreferences(try? await run(["debug", "prefs"]))
            }
            return network
        } catch {
            return Tailnet(gate: .unavailable)
        }
    }

    func select(_ exit: Exit?) async throws {
        _ = try await run(["set", "--exit-node=\(exit?.address ?? "")"])
    }

    private func run(_ arguments: [String]) async throws -> Data {
        try await Task.detached {
            let child = Process()
            child.executableURL = executable
            child.arguments = arguments
            child.environment = ProcessInfo.processInfo.environment.merging(["TAILSCALE_BE_CLI": "1"]) { _, new in new }
            let pipe = Pipe()
            child.standardInput = FileHandle.nullDevice
            child.standardOutput = pipe
            child.standardError = FileHandle.nullDevice
            try child.run()
            let deadline = DispatchWorkItem {
                if child.isRunning { child.terminate() }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 8, execute: deadline)
            defer { deadline.cancel() }
            let data = try pipe.fileHandleForReading.readToEnd()
            child.waitUntilExit()
            guard child.terminationStatus == 0 else { throw Failure.commandFailed }
            return data ?? Data()
        }.value
    }
}
