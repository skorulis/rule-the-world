import ASKCore
import Foundation

struct TestPushRequest: HTTPRequest {
    typealias ResponseType = TestPushResponse

    let endpoint = "api/debug/test_push"
    let method = "POST"
    let params: [String: String] = [:]
    let body: Data? = nil
    let headers: [String: String] = [:]

    func decode(data: Data, response: URLResponse) throws -> TestPushResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            // The debug button exists to diagnose push wiring, so surface the
            // server's error message (missing APNs config, APNs rejection reasons).
            if let result = try? JSONDecoder().decode(TestPushResponse.self, from: data) {
                throw ServerMessageError(message: "Push delivery failed", reasons: result.reasons)
            }
            if let body = try? JSONDecoder().decode(ErrorBody.self, from: data) {
                throw ServerMessageError(message: body.error, reasons: body.reasons ?? [])
            }
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(TestPushResponse.self, from: data)
    }

    private struct ErrorBody: Decodable {
        let error: String
        let reasons: [String]?
    }
}

struct ServerMessageError: LocalizedError {
    let message: String
    let reasons: [String]

    var errorDescription: String? {
        reasons.isEmpty ? message : "\(message): \(reasons.joined(separator: ", "))"
    }
}

nonisolated struct TestPushResponse: Decodable, Sendable {
    let tokens: Int
    let sent: Int
    let failed: Int
    let reasons: [String]
}
