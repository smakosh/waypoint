import AppKit
import SwiftUI

@main
@MainActor
struct Checks {
    static func main() async throws {
        _ = NSApplication.shared
        for name in ["Waypoint", "Atlantic"] {
            let asset = NSImage(contentsOfFile: "Resources/\(name).png")!
            precondition(asset.setName(name))
        }
        let build = URL(filePath: FileManager.default.currentDirectoryPath).appending(path: ".build")
        let cli = Tailscale(executable: build.appending(path: "client"))
        let model = Router(client: { cli })
        let log = build.appending(path: "commands")
        try Data().write(to: log)
        func scenario(_ name: String) throws {
            try Data(name.utf8).write(to: build.appending(path: "scenario"))
        }
        func snapshot(_ name: String, _ router: Router) throws {
            for dark in [false, true] {
                let mode = dark ? "dark" : "light"
                let view = Panel(router: router).environment(\.colorScheme, dark ? .dark : .light)
                let host = NSHostingView(rootView: view)
                host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                let window = NSWindow(
                    contentRect: NSRect(origin: .zero, size: host.fittingSize),
                    styleMask: .borderless, backing: .buffered, defer: false)
                window.contentView = host
                window.displayIfNeeded()
                host.layoutSubtreeIfNeeded()
                precondition(host.bounds.width == 380 && host.bounds.height <= 600)
                guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError() }
                host.cacheDisplay(in: host.bounds, to: image)
                try image.representation(using: .png, properties: [:])!.write(
                    to: build.appending(path: "\(name)-\(mode).png"))
            }
        }
        let setup = Router(client: { nil })
        await setup.refresh()
        precondition(setup.network.gate == .install)
        try snapshot("setup", setup)
        for (mode, gate) in [
            ("stopped", Gate.stopped), ("approval", .approval), ("login", .login), ("broken", .unavailable),
            ("empty", .ready), ("userspace", .userspace), ("notun", .unavailable),
        ] {
            try scenario(mode)
            await model.refresh()
            precondition(model.network.gate == gate && model.network.exits.isEmpty && model.network.selected == nil)
            try snapshot(mode, model)
        }
        try scenario("direct")
        await model.refresh()
        let exits = model.network.locations(matching: "", favorites: [])
        precondition(exits.map(\.name) == ["New York", "San Francisco", "Berlin", "studio-mac", "Paris"])
        precondition(exits[0].country == "USA" && exits[1].country == "United States")
        for query in ["United States", " united STA ", "US", "usa", "U.S.", "U.S.A.", "United States of America"] {
            let results = model.network.locations(matching: query, favorites: [])
            precondition(results.map(\.name) == ["New York", "San Francisco"], query)
        }
        for query in ["Germany", "Deutschland", "Berlin", "de-ber-wg"] {
            precondition(model.network.locations(matching: query, favorites: []) == [exits[2]], query)
        }
        precondition(model.network.locations(matching: "", favorites: [exits[2].id]).first == exits[2])
        let ny = exits[0]
        precondition(ny.peerID == "ny2" && !model.network.canDisconnect)
        try scenario("rotated")
        await model.route(to: ny)
        precondition(model.network.selected == nil && model.error != nil)
        let replacements = model.network.locations(matching: "New York", favorites: [ny.id])
        precondition(replacements.map(\.peerID) == ["ny1"], "An expired server displaced a usable city exit")
        try scenario("userspace")
        await model.route(to: ny)
        precondition(model.network.gate == .userspace && !model.network.canDisconnect)
        try scenario("direct")
        await model.refresh()
        try snapshot("direct", model)
        await model.route(to: exits[4])
        precondition(model.network.selected == nil && model.error != nil)
        try scenario("empty")
        await model.route(to: ny)
        precondition(model.network.selected == nil && model.error != nil)
        try scenario("direct")
        await model.refresh()
        await model.route(to: ny)
        precondition(model.network.selected == ny && model.error == nil)
        try snapshot("connected", model)
        await model.route(to: exits[2])
        precondition(model.network.selected == ny && model.error != nil)
        try snapshot("denied", model)
        await model.route(to: nil)
        precondition(model.network.selected == nil && model.error == nil)
        await model.route(to: exits[3])
        precondition(model.network.selected == nil && model.error != nil)
        try scenario("lost")
        await model.refresh()
        precondition(model.network.selected?.online == false)
        try snapshot("lost", model)
        await model.route(to: nil)
        precondition(model.network.selected == nil && model.error == nil)
        let blocked = ["missing", "pending", "auto", "withdrawn", "unknown", "expired"]
        for mode in blocked {
            try scenario(mode)
            await model.refresh()
            precondition(model.network.selected?.online == false && model.network.canDisconnect, mode)
            precondition(model.network.exits.isEmpty, "Invalid exit offered in \(mode)")
            if mode == "expired" { precondition(model.network.selected?.expired == true) }
            if ["missing", "withdrawn", "expired"].contains(mode) { try snapshot(mode, model) }
            await model.route(to: nil)
            precondition(model.network.gate == .ready && !model.network.canDisconnect && model.error == nil, mode)
        }
        for mode in ["restricted", "invalid"] {
            try scenario(mode)
            await model.refresh()
            precondition(!model.network.routeKnown && model.network.canDisconnect)
            if mode == "restricted" { try snapshot(mode, model) }
            await model.route(to: nil)
            precondition(model.network.routeKnown && !model.network.canDisconnect)
        }
        try scenario("broken")
        let updates = AsyncStream<Tailnet>.makeStream()
        model.onStatus = { updates.continuation.yield($0) }
        let background = Task { await model.poll(every: .milliseconds(50)) }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(8))
            updates.continuation.finish()
        }
        var events = updates.stream.makeAsyncIterator()
        let failed = await events.next()
        precondition(failed?.gate == .unavailable)
        try scenario("connected")
        var recovered = false
        while let event = await events.next() {
            if event.selected == ny {
                recovered = true
                break
            }
        }
        background.cancel()
        timeout.cancel()
        model.onStatus = nil
        precondition(recovered, "Menu bar did not recover after the CLI came back")
        let commands = try String(contentsOf: log, encoding: .utf8).split(separator: "\n")
        precondition(
            commands == [
                "--exit-node=100.64.1.3", "--exit-node=100.64.1.4", "--exit-node=", "--exit-node=100.64.1.8",
                "--exit-node=",
            ] + Array(repeating: "--exit-node=", count: blocked.count + 2))
        precondition(PublicIP(trace: "ip=2001:db8::1\nloc=US\n")?.code == "US")
        precondition(PublicIP(trace: "ip=not-an-ip\nloc=US\n") == nil)
        precondition(PublicIP(trace: "ip=192.0.2.1\nloc=US\nwarp=plus\n")?.usingWARP == true)
        print(
            "Passed: setup, client states, location grouping, US priority, favorites, search, route changes, stale/offline/rejected/unconfirmed exits, missing/withdrawn/expired exit recovery and city fallback, userspace refusal, background retry, IP parsing, light/dark panels."
        )
    }
}
