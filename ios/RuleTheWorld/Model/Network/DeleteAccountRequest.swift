import ASKCore
import Foundation

struct DeleteAccountRequest: HTTPRequest {
    typealias ResponseType = DeleteAccountResponse

    let endpoint = "api/me"
    let method = "DELETE"
    let params: [String: String] = [:]
    let headers = ["Content-Type": "application/json"]
    let body: Data?

    init() throws {
        body = try JSONEncoder().encode(["confirmation": "delete"])
    }

    func decode(data: Data, response: URLResponse) throws -> DeleteAccountResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(DeleteAccountResponse.self, from: data)
    }
}

nonisolated struct DeleteAccountResponse: Decodable, Sendable {
    let deleted: Bool
}
