import AppKit
import SwiftUI

@main
@MainActor
final class Waypoint: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let router = Router()
    private var polling: Task<Void, Never>?

    static func main() {
        let app = NSApplication.shared
        let delegate = Waypoint()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.action = #selector(toggle)
        item.button?.target = self
        item.button?.font = .systemFont(ofSize: 11, weight: .semibold)
        item.button?.imagePosition = .imageLeading
        item.button?.setAccessibilityLabel("Waypoint")
        updateItem(router.network)
        router.onStatus = { [weak self] network in self?.updateItem(network) }
        popover.behavior = .transient
        popover.delegate = self
        let host = NSHostingController(rootView: Panel(router: router))
        host.sizingOptions = []
        popover.contentViewController = host
        popover.contentSize = NSSize(width: Style.width, height: Style.height)
        DispatchQueue.main.async { self.show() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    private func updateItem(_ network: Tailnet) {
        guard let button = item.button else { return }
        let exit = network.selected
        let warning: String?
        if network.gate == .userspace {
            warning = "Userspace only, not routing this Mac"
        } else if network.gate == .unavailable || !network.routeKnown {
            warning = "Route status unknown"
        } else if exit?.online == false {
            warning = "Exit unavailable"
        } else {
            warning = nil
        }
        let icon = warning != nil ? "exclamationmark.circle" : exit == nil ? "location.circle" : "location.circle.fill"
        let image = NSImage(systemSymbolName: icon, accessibilityDescription: "Waypoint")?
            .withSymbolConfiguration(.init(pointSize: 16, weight: .medium))
        image?.isTemplate = true
        button.image = image
        button.title = exit.map { $0.code.isEmpty ? "" : " \($0.code)" } ?? ""
        button.toolTip = (warning ?? exit?.name).map { "Waypoint: \($0)" } ?? "Waypoint"
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { show() }
    }

    private func show() {
        guard let button = item.button, !popover.isShown else { return }
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        polling?.cancel()
        polling = Task {
            await router.refresh()
            await router.poll(every: .seconds(12))
        }
    }

    func popoverDidClose(_ notification: Notification) {
        router.clearIP()
        polling?.cancel()
        polling = Task { await router.poll(every: .seconds(60)) }
    }
}
