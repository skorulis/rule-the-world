import ASKCore
import Foundation

struct LeaderboardsRequest: HTTPRequest {
    typealias ResponseType = GlobalLeaderboards

    let endpoint = "api/leaderboards"
    let method = "GET"
    let params: [String: String] = [:]
    let body: Data? = nil
    let headers: [String: String] = [:]

    func decode(data: Data, response: URLResponse) throws -> GlobalLeaderboards {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(GlobalLeaderboards.self, from: data)
    }
}
