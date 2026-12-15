import Foundation
import Network

enum Gate {
    case checking, install, login, approval, stopped, unavailable, userspace, ready
}

func validIP(_ value: String) -> Bool {
    IPv4Address(value) != nil || IPv6Address(value) != nil
}

func countryCode(_ value: String?) -> String {
    let code = value?.uppercased() ?? ""
    return code.utf8.count == 2 && code.utf8.allSatisfy { (65...90).contains($0) } ? code : ""
}

private func englishCountryName(_ code: String) -> String {
    guard !code.isEmpty else { return "" }
    return Locale(identifier: "en").localizedString(forRegionCode: code) ?? code
}

func flag(_ code: String) -> String {
    String(String.UnicodeScalarView(code.unicodeScalars.compactMap { UnicodeScalar($0.value + 127397) }))
}

struct Exit: Identifiable, Equatable {
    let id: String
    let peerID: String
    let address: String
    let name: String
    let host: String
    var code = ""
    var country = ""
    var online = false
    var expired = false
    var priority = 0

    static func unavailable(_ id: String) -> Exit {
        Exit(id: id, peerID: id, address: "", name: "Missing exit", host: "")
    }

    var detail: String { country.isEmpty || name == country ? (host == name ? "Tailnet device" : host) : country }
}

struct Tailnet {
    let gate: Gate
    var exits = [Exit]()
    var selected: Exit?
    var routeKnown = true
    var canDisconnect: Bool { selected != nil || !routeKnown }

    mutating func checkPreferences(_ data: Data?) {
        guard let data, let prefs = try? JSONDecoder().decode(ExitPreferences.self, from: data),
            prefs.id != nil || prefs.ip != nil || prefs.automatic != nil
        else {
            routeKnown = false
            return
        }
        if let configured = [prefs.automatic, prefs.id, prefs.ip].compactMap({ $0 }).first(where: { !$0.isEmpty }) {
            selected = Exit.unavailable(configured)
        }
    }

    func locations(matching search: String, favorites: Set<String>) -> [Exit] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let alias = query.lowercased().replacingOccurrences(of: ".", with: "")
        let usOnly = ["us", "usa", "united states of america"].contains(alias)
        return exits.filter { exit in
            if query.isEmpty { return true }
            if usOnly, !exit.code.isEmpty { return exit.code == "US" }
            return [exit.name, exit.host, exit.code, exit.country].contains { $0.localizedStandardContains(query) }
                || englishCountryName(exit.code).localizedStandardContains(query)
        }.sorted { a, b in
            if a.online != b.online { return a.online }
            if favorites.contains(a.id) != favorites.contains(b.id) { return favorites.contains(a.id) }
            if a.code != b.code, a.code == "US" || b.code == "US" { return a.code == "US" }
            if a.name == b.name { return a.id < b.id }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    static func decode(_ data: Data) throws -> Tailnet {
        let status = try JSONDecoder().decode(Status.self, from: data)
        switch status.backendState {
        case "NeedsLogin": return Tailnet(gate: .login)
        case "NeedsMachineAuth": return Tailnet(gate: .approval)
        case "Stopped": return Tailnet(gate: .stopped)
        case "Running":
            guard let tun = status.tun else { return Tailnet(gate: .unavailable) }
            guard tun else { return Tailnet(gate: .userspace) }
        default: return Tailnet(gate: .unavailable)
        }
        let peers = status.peers ?? [:]
        let active = status.selection
        let selectedID = active?.id ?? peers.values.first(where: { $0.exitNode == true })?.id
        var choices = [String: Exit]()
        var selected = selectedID.map(Exit.unavailable)
        for peer in peers.values {
            guard var exit = peer.destination else { continue }
            if exit.peerID == selectedID {
                exit.online = exit.online && active?.online != false
                selected = exit
            }
            guard peer.offersExit else { continue }
            if let other = choices[exit.id] {
                let otherRank = (other.online ? 1 : 0, other.peerID == selectedID ? 1 : 0, other.priority, other.peerID)
                let rank = (exit.online ? 1 : 0, exit.peerID == selectedID ? 1 : 0, exit.priority, exit.peerID)
                if otherRank > rank { continue }
            }
            choices[exit.id] = exit
        }
        return Tailnet(gate: .ready, exits: Array(choices.values), selected: selected)
    }
}

private struct ExitPreferences: Decodable {
    let id, ip, automatic: String?
    enum CodingKeys: String, CodingKey {
        case id = "ExitNodeID"
        case ip = "ExitNodeIP"
        case automatic = "AutoExitNode"
    }
}

private struct Status: Decodable {
    struct Selection: Decodable {
        let id: String
        let online: Bool?
        enum CodingKeys: String, CodingKey {
            case id = "ID"
            case online = "Online"
        }
    }

    let backendState: String
    let tun: Bool?
    let selection: Selection?
    let peers: [String: Device]?
    enum CodingKeys: String, CodingKey {
        case backendState = "BackendState"
        case tun = "TUN"
        case selection = "ExitNodeStatus"
        case peers = "Peer"
    }
}

private struct Device: Decodable {
    struct Place: Decodable {
        let country, code, city, cityCode: String?
        let priority: Int?
        enum CodingKeys: String, CodingKey {
            case country = "Country"
            case code = "CountryCode"
            case city = "City"
            case cityCode = "CityCode"
            case priority = "Priority"
        }
    }

    let id, hostName, dnsName: String?
    let addresses: [String]?
    let exitNodeOption, exitNode, online, expired: Bool?
    let location: Place?
    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case hostName = "HostName"
        case dnsName = "DNSName"
        case addresses = "TailscaleIPs"
        case exitNodeOption = "ExitNodeOption"
        case exitNode = "ExitNode"
        case online = "Online"
        case expired = "Expired"
        case location = "Location"
    }

    var offersExit: Bool { exitNodeOption == true && expired != true }

    var destination: Exit? {
        guard let id, !id.isEmpty, let ip = addresses?.first(where: validIP) else { return nil }
        let dns = (dnsName ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let host = dns.split(separator: ".").first.map(String.init) ?? hostName ?? ip
        let code = countryCode(location?.code)
        let country = location?.country ?? englishCountryName(code)
        let city = location?.city ?? ""
        let grouped = dns.hasSuffix(".mullvad.ts.net") && !city.isEmpty && !code.isEmpty
        let key = grouped ? "mullvad:\(code):\(location?.cityCode ?? city)" : id
        return Exit(
            id: key, peerID: id, address: ip,
            name: !city.isEmpty ? city : (country.isEmpty ? host : country),
            host: host, code: code, country: country, online: offersExit && online == true, expired: expired == true,
            priority: location?.priority ?? 0)
    }
}
