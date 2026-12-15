import Foundation

struct PublicIP: Equatable {
    let address: String
    let code: String
    let usingWARP: Bool

    init?(trace: String) {
        let lines = trace.split(whereSeparator: \.isNewline)
        guard let ip = lines.first(where: { $0.hasPrefix("ip=") }).map({ String($0.dropFirst(3)) }),
            validIP(ip)
        else { return nil }
        address = ip
        usingWARP = lines.contains("warp=on") || lines.contains("warp=plus")
        code = countryCode(lines.first(where: { $0.hasPrefix("loc=") }).map { String($0.dropFirst(4)) })
    }

    static func check() async -> PublicIP? {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let request = URLRequest(
            url: URL(string: "https://www.cloudflare.com/cdn-cgi/trace")!,
            cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        guard let (data, response) = try? await session.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return PublicIP(trace: String(decoding: data, as: UTF8.self))
    }
}
