import SwiftUI

@MainActor
enum Links {
    static let macSetup = URL(string: "https://tailscale.com/docs/install/mac")!
    static let download = URL(string: "https://tailscale.com/download/mac")!
    static let device = URL(string: "https://tailscale.com/docs/features/exit-nodes/configure")!
    static let mullvad = URL(string: "https://tailscale.com/docs/features/exit-nodes/mullvad-exit-nodes")!
    static let usage = URL(string: "https://tailscale.com/docs/features/exit-nodes/use")!
    static let settings = URL(string: "https://console.tailscale.com/admin/settings/general")!
    static let approval = URL(string: "https://console.tailscale.com/admin/machines")!
}

enum Style {
    static let width: CGFloat = 380
    static let height: CGFloat = 536
    static let inset: CGFloat = 16
    static let radius: CGFloat = 12
    static let mint = Color(red: 0.41, green: 0.97, blue: 0.83)
    static let navy = Color(red: 0.05, green: 0.10, blue: 0.20)
    static func accent(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? mint : Color(red: 0, green: 0.40, blue: 0.37)
    }
}

struct Panel: View {
    let router: Router
    @Environment(\.colorScheme) private var scheme
    @State private var search = ""

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            RouteCard(router: router)
                .padding(.horizontal, Style.inset)
            VStack(spacing: 0) {
                if let error = router.error {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(error).font(.system(size: 12, weight: .medium)).fixedSize(
                            horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button {
                            router.error = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .accessibilityLabel("Dismiss message").foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: Style.radius))
                    .padding(.horizontal, Style.inset).padding(.top, 12)
                }
                if router.network.gate == .checking {
                    ProgressView().controlSize(.small).frame(maxHeight: .infinity)
                } else if router.network.gate == .ready && !router.network.exits.isEmpty {
                    Locations(router: router, search: $search)
                } else {
                    Setup(gate: router.network.gate, canDisconnect: router.network.canDisconnect)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            IPBar(router: router)
        }
        .frame(width: Style.width, height: Style.height)
        .background(scheme == .dark ? Color(white: 0.115) : Color(white: 0.985))
        .tint(Style.accent(scheme))
        .buttonStyle(.plain)
        .onChange(of: router.network.gate) { search = "" }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSImage(named: "Waypoint") ?? NSApp.applicationIconImage)
                .resizable().frame(width: 32, height: 32).accessibilityHidden(true)
            Text("Waypoint").font(.system(size: 18, weight: .bold, design: .rounded))
            Spacer()
            Button {
                router.error = nil
                Task { await router.refresh() }
            } label: {
                if router.refreshing {
                    ProgressView().controlSize(.small).frame(width: 28, height: 28)
                } else {
                    Image(systemName: "arrow.clockwise").frame(width: 28, height: 28).contentShape(Rectangle())
                }
            }
            .disabled(router.switching || router.refreshing)
            .keyboardShortcut("r")
            .help("Refresh Tailscale status (⌘R)").accessibilityLabel("Refresh status")
            Menu {
                if let app = Tailscale.app {
                    Button("Open Tailscale") { NSWorkspace.shared.open(app) }
                } else {
                    Link("Get Tailscale…", destination: Links.download)
                }
                Divider()
                Link("Set up an exit node…", destination: Links.device)
                Link("Add Mullvad VPN…", destination: Links.mullvad)
                Link("How routing works…", destination: Links.usage)
                Divider()
                Button(router.network.selected == nil ? "Quit Waypoint" : "Quit Waypoint and Keep Route") {
                    NSApp.terminate(nil)
                }.keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Waypoint menu").accessibilityLabel("Waypoint menu")
        }
        .font(.system(size: 16, weight: .medium))
        .padding(.horizontal, Style.inset).frame(height: 56)
    }
}

private struct IPBar: View {
    let router: Router
    @Environment(\.colorScheme) private var scheme
    @State private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "network").font(.system(size: 15)).foregroundStyle(.secondary)
            switch router.lookup {
            case .idle, .loading, .failed:
                Text(router.lookup == .failed ? "IP check failed" : "Public IP")
                    .foregroundStyle(.secondary)
                Spacer()
                if router.lookup == .loading {
                    ProgressView().controlSize(.small)
                } else {
                    Button(router.lookup == .failed ? "Retry via Cloudflare" : "Check via Cloudflare") { check() }
                        .foregroundStyle(Style.accent(scheme))
                        .help("Send one request to Cloudflare to see your public IP and country")
                }
            case .result(let ip):
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(ip.address, forType: .string)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(ip.address).monospaced().lineLimit(1).truncationMode(.middle)
                        Image(systemName: copied ? "checkmark" : "doc.on.doc").foregroundStyle(Style.accent(scheme))
                    }
                }.help("Copy \(ip.address)")
                Spacer(minLength: 0)
                if ip.usingWARP {
                    Text("WARP").font(.caption.bold()).fixedSize()
                        .help("Cloudflare WARP is active and may affect your public IP.")
                }
                if let code = router.network.selected?.code, !code.isEmpty, !ip.code.isEmpty, code != ip.code {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        .help("Cloudflare sees a different country from the selected exit node.")
                }
                Text("\(flag(ip.code)) \(ip.code)").fixedSize().help("Country reported by Cloudflare")
                Button {
                    check()
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 24, height: 24)
                }
                .help("Check again via Cloudflare").accessibilityLabel("Recheck public IP")
            }
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 20).frame(height: 48)
        .disabled(router.switching)
    }

    private func check() {
        copied = false
        Task { await router.checkIP() }
    }
}
