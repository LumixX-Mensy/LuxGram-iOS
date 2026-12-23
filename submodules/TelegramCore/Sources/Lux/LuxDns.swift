import Foundation
import MtProtoKit
import SwiftSignalKit

/// Asks for the address of a proxy over HTTPS, so the network of the phone does not learn its name. Telegram's own servers
/// are kept as addresses and are never asked for by name.
public enum LuxDns {
    public static let usualServer = "https://1.1.1.1/dns-query"

    private static let known = Atomic<[String: (address: String, until: Double)]>(value: [:])

    /// The server written by the user. Nil for anything but a full address that begins with https.
    public static func server(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: text.isEmpty ? LuxDns.usualServer : text), components.scheme?.lowercased() == "https", let host = components.host, !host.isEmpty else {
            return nil
        }
        return components.url
    }

    /// The switch is read with every question, a change needs no restart. No answer means that the phone looks itself.
    static func install() {
        LuxNetwork.resolver = { hostname, completion in
            let settings = LuxSettings.current
            guard settings.privateDns, let server = LuxDns.server(settings.dnsServer), var components = URLComponents(url: server, resolvingAgainstBaseURL: false) else {
                completion(nil)
                return
            }
            let key = "\(server.absoluteString) \(hostname)"
            if let known = LuxDns.known.with({ $0[key] }), known.until > Date().timeIntervalSince1970 {
                completion(known.address)
                return
            }
            var items = components.queryItems ?? []
            items.append(URLQueryItem(name: "name", value: hostname))
            items.append(URLQueryItem(name: "type", value: "A"))
            components.queryItems = items
            guard let url = components.url else {
                completion(nil)
                return
            }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5.0)
            request.setValue("application/dns-json", forHTTPHeaderField: "Accept")
            URLSession.shared.dataTask(with: request, completionHandler: { data, response, _ in
                guard let data, (response as? HTTPURLResponse)?.statusCode == 200, let answer = try? JSONDecoder().decode(Answer.self, from: data), let record = answer.records?.first(where: { $0.type == 1 && LuxDns.isAddress($0.data) }) else {
                    completion(nil)
                    return
                }
                let until = Date().timeIntervalSince1970 + Double(max(60, min(3600, record.ttl ?? 300)))
                let _ = LuxDns.known.modify { known in
                    var known = known
                    known[key] = (record.data, until)
                    return known
                }
                completion(record.data)
            }).resume()
        }
    }

    private static func isAddress(_ text: String) -> Bool {
        var address = in_addr()
        return inet_pton(AF_INET, text, &address) == 1
    }

    private struct Answer: Decodable {
        struct Record: Decodable {
            let type: Int
            let data: String
            let ttl: Int?

            enum CodingKeys: String, CodingKey {
                case type
                case data
                case ttl = "TTL"
            }
        }

        let records: [Record]?

        enum CodingKeys: String, CodingKey {
            case records = "Answer"
        }
    }
}
