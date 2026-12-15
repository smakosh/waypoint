import SwiftUI

struct RouteCard: View {
    let router: Router
    private var network: Tailnet { router.network }
    private var selection: Exit? { network.selected }
    private var shortcut: Exit? {
        let online = network.locations(matching: "", favorites: router.favorites).filter(\.online)
        return online.first(where: { $0.code == "US" }) ?? online.first(where: { router.favorites.contains($0.id) })
    }

    private var status: (String, Color) {
        if router.switching { return ("Switching route", .yellow) }
        if !network.routeKnown { return ("Unverified", .orange) }
        if selection?.expired == true { return ("Exit key expired", .orange) }
        if let selection { return selection.online ? ("Exit active", Style.mint) : ("Exit unavailable", .orange) }
        switch network.gate {
        case .checking: return ("Checking", .white)
        case .install: return ("Get started", Style.mint)
        case .ready: return ("Tailscale ready", Style.mint)
        case .unavailable: return ("Not responding", .orange)
        case .userspace: return ("Proxy only", .orange)
        default: return ("Action needed", .orange)
        }
    }

    private var headline: String {
        if !network.routeKnown { return "Route unknown" }
        if let selection { return selection.country.isEmpty ? selection.name : selection.country }
        switch network.gate {
        case .checking: return "Checking\nTailscale"
        case .install: return "Change your\nIP location"
        case .login: return "Sign in to\nTailscale"
        case .approval: return "Approve\nthis Mac"
        case .stopped, .unavailable: return "Connect\nTailscale"
        case .userspace: return "System tunnel\nrequired"
        case .ready: return network.exits.isEmpty ? "Add your first\nlocation" : "Direct route"
        }
    }

    private var subtitle: String? {
        if let selection {
            if !selection.online { return "Traffic may be blocked" }
            return selection.name == headline ? selection.detail : selection.name
        }
        if !network.routeKnown { return "Can’t read exit preferences" }
        if network.gate == .ready && !network.exits.isEmpty { return "Choose a location below" }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(status.1).frame(width: 7, height: 7).shadow(color: status.1.opacity(0.55), radius: 4)
                Text(status.0.uppercased()).font(.system(size: 10, weight: .bold)).tracking(1.1)
                    .foregroundStyle(status.1)
            }
            Spacer(minLength: 4)
            Text(headline).font(.system(size: 24, weight: .bold, design: .rounded))
                .lineLimit(subtitle == nil ? 2 : 1).minimumScaleFactor(0.64).truncationMode(.middle)
            if let subtitle {
                Text(subtitle).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                    .padding(.top, 3).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            action
        }
        .foregroundStyle(.white)
        .frame(width: 184, alignment: .leading)
        .padding(.vertical, 16).padding(.leading, 20)
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 152)
        .background { Image(nsImage: NSImage(named: "Atlantic") ?? NSImage()).resizable() }
        .background(Style.navy)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder private var action: some View {
        Group {
            if router.switching {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Switching…")
                }
            } else if network.canDisconnect {
                Button {
                    Task { await router.route(to: nil) }
                } label: {
                    Label("Disconnect", systemImage: "power")
                }.help("Stop using this exit node without disconnecting Tailscale")
            } else if network.gate == .ready, let shortcut {
                let title = shortcut.code == "US" ? "Connect to US" : shortcut.name
                Button {
                    Task { await router.route(to: shortcut) }
                } label: {
                    Label(title, systemImage: "location.fill").lineLimit(1)
                }.help("Route this Mac through \(shortcut.name) (\(shortcut.host))")
            } else if network.gate == .userspace {
                Button("Mac setup guide ↗") { NSWorkspace.shared.open(Links.macSetup) }
            } else if network.gate == .install {
                Button {
                    NSWorkspace.shared.open(Links.download)
                } label: {
                    HStack(spacing: 8) {
                        Text("Get Tailscale")
                        Image(systemName: "arrow.up.right")
                    }
                }
            } else if network.gate == .approval {
                Button("Manage devices ↗") { NSWorkspace.shared.open(Links.approval) }
            } else if network.gate == .ready || network.gate == .checking {
                Button {
                    Task { await router.refresh() }
                } label: {
                    Label("Refresh locations", systemImage: "arrow.clockwise")
                }.disabled(router.refreshing)
            } else if let app = Tailscale.app {
                Button("Open Tailscale ↗") { NSWorkspace.shared.open(app) }
            } else {
                Button("Check again") { Task { await router.refresh() } }
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .buttonStyle(RouteButtonStyle())
    }
}

private struct RouteButtonStyle: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Style.navy)
            .padding(.horizontal, 14).frame(height: 32)
            .background(hover ? .white : Style.mint, in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
            .onHover { hover = $0 }
    }
}
