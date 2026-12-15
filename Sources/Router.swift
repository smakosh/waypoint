import Foundation
import Observation

@MainActor @Observable
final class Router {
    enum Lookup: Equatable {
        case idle, loading, failed
        case result(PublicIP)
    }

    private let client: @MainActor () -> Tailscale?
    private var revision = 0
    private var lookupID = UUID()
    private(set) var network = Tailnet(gate: .checking)
    private(set) var switching = false
    private(set) var refreshing = false
    private(set) var lookup = Lookup.idle
    private(set) var favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
    var error: String?
    var onStatus: ((Tailnet) -> Void)?

    init(client: @escaping @MainActor () -> Tailscale? = Tailscale.installed) {
        self.client = client
    }

    func star(_ exit: Exit) {
        if !favorites.insert(exit.id).inserted { favorites.remove(exit.id) }
        UserDefaults.standard.set(Array(favorites), forKey: "favorites")
    }

    func clearIP() {
        lookupID = UUID()
        lookup = .idle
    }

    func checkIP() async {
        guard !switching, lookup != .loading else { return }
        let token = lookupID
        lookup = .loading
        let result = await PublicIP.check()
        guard token == lookupID else { return }
        lookup = result.map(Lookup.result) ?? .failed
    }

    private func apply(_ value: Tailnet) {
        if value.selected != network.selected || value.gate != network.gate || value.routeKnown != network.routeKnown {
            clearIP()
            error = nil
        }
        network = value
        onStatus?(value)
    }

    func poll(every interval: Duration) async {
        while !Task.isCancelled {
            do { try await Task.sleep(for: interval) } catch { return }
            await refresh()
        }
    }

    func refresh() async {
        guard !switching, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        let start = revision
        let status = await client()?.status() ?? Tailnet(gate: .install)
        if start == revision { apply(status) }
    }

    func route(to target: Exit?) async {
        guard !switching else { return }
        revision += 1
        switching = true
        defer { switching = false }
        clearIP()
        error = nil
        guard let cli = client() else {
            apply(Tailnet(gate: .install))
            return
        }
        let previous = network.selected
        let current = await cli.status()
        apply(current)
        guard current.gate == .ready else { return }
        guard current.selected?.peerID == previous?.peerID else {
            error = "The route changed in Tailscale. Check it and try again."
            return
        }
        if let target, !target.online || !current.exits.contains(target) {
            error = "That exit node is no longer available. Choose another."
            return
        }
        do {
            try await cli.select(target)
        } catch {
            apply(await cli.status())
            self.error = "Tailscale rejected the change. Check your exit node permissions."
            return
        }
        for delay in [0, 250, 500, 1000] {
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
            let updated = await cli.status()
            if updated.gate == .ready, updated.routeKnown, updated.selected?.peerID == target?.peerID,
                updated.selected?.online != false
            {
                apply(updated)
                return
            }
            if delay == 1000 { apply(updated) }
        }
        error = "Tailscale hasn’t confirmed the new route. Check before continuing."
    }
}
