import ASKCore
import Foundation

struct EventLogRequest: HTTPRequest {
    typealias ResponseType = EventLogResponse

    let endpoint = "api/me/events"
    let method = "GET"
    let params: [String: String] = [:]
    let body: Data? = nil
    let headers: [String: String] = [:]

    func decode(data: Data, response: URLResponse) throws -> EventLogResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(EventLogResponse.self, from: data)
    }
}

nonisolated struct EventLogResponse: Decodable, Sendable {
    let events: [PlayerEvent]
}
