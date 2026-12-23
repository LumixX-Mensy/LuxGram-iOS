import Foundation

public final class LuxDns {
    public static var dohURL: URL? {
        let settings = LuxSettings.current
        guard settings.dnsOverHttps else { return nil }
        let server = settings.customDnsServer.isEmpty ? "https://1.1.1.1/dns-query" : settings.customDnsServer
        return URL(string: server)
    }

    public static func resolve(hostname: String, completion: @escaping ([String]) -> Void) {
        guard let url = dohURL else {
            completion([])
            return
        }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "name", value: hostname),
            URLQueryItem(name: "type", value: "A")
        ]
        var request = URLRequest(url: components.url!)
        request.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 5

        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let answers = json["Answer"] as? [[String: Any]] else {
                completion([])
                return
            }
            let ips = answers.compactMap { $0["data"] as? String }
            completion(ips)
        }.resume()
    }
}
