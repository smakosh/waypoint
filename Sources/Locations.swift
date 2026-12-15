import SwiftUI

struct Setup: View {
    let gate: Gate
    let canDisconnect: Bool
    @Environment(\.colorScheme) private var scheme

    private var instruction: String {
        switch gate {
        case .install: return "Install Tailscale, sign in and allow the VPN configuration when macOS asks."
        case .login: return "Finish signing in to Tailscale, then return to Waypoint. Your locations will appear here."
        case .approval: return "Ask your Tailscale admin to approve this Mac, then refresh Waypoint."
        case .stopped: return "Turn on Tailscale on this Mac, then refresh Waypoint."
        default: return "Start Tailscale and check that it’s connected, then refresh Waypoint."
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if gate == .userspace {
                    step(
                        "1", "Use a system tunnel",
                        "Tailscale is in userspace mode. Only apps set up to use its proxy go through it.")
                    step(
                        "2", "Connect the Mac client",
                        "Use Tailscale for Mac with its VPN configuration, or run the daemon with a system tunnel. Don’t run both clients at once."
                    )
                } else if canDisconnect {
                    step(
                        "1", "Restore your connection",
                        "Disconnect to clear the exit setting. Your Mac will stay on Tailscale.")
                    VStack(alignment: .leading, spacing: 12) {
                        step("2", "Choose a replacement", "Add an exit node, then refresh locations.")
                        options
                    }
                } else if gate == .ready {
                    step(
                        "1", "Add an exit node",
                        "Use a device in the US or enable Mullvad VPN in Tailscale’s General settings.")
                    options
                    step(
                        "2", "Refresh locations",
                        "Give this Mac access, then pick a city or device to route your traffic through it.")
                } else {
                    step("1", gate == .approval ? "Approve this Mac" : "Connect this Mac", instruction)
                    VStack(alignment: .leading, spacing: 12) {
                        step(
                            "2", "Add an exit node",
                            "For a US IP, use a device in the United States or choose a US city with Mullvad.")
                        options
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }.scrollBounceBehavior(.basedOnSize)
    }

    private func step(_ number: String, _ title: String, _ description: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Style.accent(scheme)).frame(width: 24, height: 24)
                .background(Style.accent(scheme).opacity(0.11), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold)).padding(.top, 2)
                Text(description).font(.system(size: 13)).lineSpacing(2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var options: some View {
        VStack(spacing: 0) {
            option("Use your own device", icon: "desktopcomputer", url: Links.device)
            Divider().padding(.leading, 40)
            option(
                "Set up Mullvad VPN", icon: "globe.americas", url: gate == .ready ? Links.settings : Links.mullvad,
                paid: true)
        }
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Style.radius))
        .padding(.leading, 36)
    }

    private func option(_ title: String, icon: String, url: URL, paid: Bool = false) -> some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(Style.accent(scheme)).frame(width: 20)
                Text(title).fontWeight(.medium)
                if paid {
                    Text("Paid").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(.primary.opacity(0.07), in: Capsule())
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(
                    .secondary)
            }
            .padding(.horizontal, 12).frame(height: 40).contentShape(Rectangle())
        }.help(url == Links.settings ? "Open Tailscale’s General settings" : "Open Tailscale’s setup guide")
    }
}

struct Locations: View {
    let router: Router
    @Binding var search: String
    @Environment(\.colorScheme) private var scheme
    @FocusState private var searching: Bool

    var body: some View {
        let exits = router.network.locations(matching: search, favorites: router.favorites)
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find a country, city or device", text: $search)
                    .textFieldStyle(.plain).focused($searching)
                    .onExitCommand {
                        search = ""
                        searching = false
                    }
                if !search.isEmpty {
                    Button {
                        search = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10).stroke(
                    searching ? Style.accent(scheme) : Color.primary.opacity(0.07))
            )
            .padding(.horizontal, Style.inset).padding(.top, 16)
            if exits.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                    Text("No matching locations").fontWeight(.semibold)
                    Button("Clear search") { search = "" }.foregroundStyle(Style.accent(scheme))
                }.frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(exits) { exit in
                            LocationRow(exit: exit, router: router)
                        }
                    }.padding(.horizontal, Style.inset).padding(.bottom, 8)
                }
                .id(search)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }
}

private struct LocationRow: View {
    let exit: Exit
    let router: Router
    @Environment(\.colorScheme) private var scheme
    @State private var hover = false

    var body: some View {
        let active = router.network.selected?.peerID == exit.peerID
        let starred = router.favorites.contains(exit.id)
        let accent = Style.accent(scheme)
        HStack(spacing: 8) {
            Button {
                Task { await router.route(to: exit) }
            } label: {
                HStack(spacing: 12) {
                    Group {
                        if exit.code.isEmpty {
                            Image(systemName: "desktopcomputer").foregroundStyle(.secondary)
                        } else {
                            Text(flag(exit.code)).font(.system(size: 23))
                        }
                    }.frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exit.name).font(.system(size: 13, weight: .semibold))
                        Text(exit.detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
                    }.lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    if !exit.online {
                        Text("Offline").font(.caption).foregroundStyle(.secondary)
                    } else if active {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                    } else if hover {
                        Text("Connect").font(.caption).foregroundStyle(accent)
                    }
                }
                .frame(height: 50).contentShape(Rectangle())
            }
            .buttonStyle(LocationButtonStyle())
            .disabled(active || !exit.online || router.switching)
            .opacity(exit.online ? 1 : 0.72)
            .help("\(exit.host) · \(exit.address)")
            .accessibilityValue(!exit.online ? "Offline" : active ? "Current exit node" : "Connect")
            Button {
                router.star(exit)
            } label: {
                Image(systemName: starred ? "star.fill" : "star")
                    .foregroundStyle(starred ? Color.orange : Color.secondary.opacity(0.74))
                    .frame(width: 28, height: 32).contentShape(Rectangle())
            }
            .help(starred ? "Remove from favorites" : "Add to favorites")
            .accessibilityLabel(starred ? "Unstar \(exit.name)" : "Star \(exit.name)")
        }
        .padding(.horizontal, 8)
        .background(
            active ? accent.opacity(0.10) : .primary.opacity(hover ? 0.05 : 0),
            in: RoundedRectangle(cornerRadius: Style.radius)
        )
        .onHover { hover = $0 }
    }
}

private struct LocationButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}
