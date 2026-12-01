import ASKCore
import Foundation

struct StatsRequest: HTTPRequest {
    typealias ResponseType = PlayerStats

    let endpoint = "api/me/stats"
    let method = "GET"
    let params: [String: String] = [:]
    let body: Data? = nil
    let headers: [String: String] = [:]

    func decode(data: Data, response: URLResponse) throws -> PlayerStats {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(PlayerStats.self, from: data)
    }
}
