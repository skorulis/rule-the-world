#if DEBUG
import ASKCore
import Foundation

struct ResetTutorialQuestsRequest: HTTPRequest {
    typealias ResponseType = ResetTutorialQuestsResponse
    let endpoint = "api/debug/tutorial-quests/reset"
    let method = "POST"
    let params: [String: String] = [:]
    let body: Data? = nil
    let headers: [String: String] = [:]

    func decode(data: Data, response: URLResponse) throws -> ResetTutorialQuestsResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw (try? JSONDecoder().decode(QuestRequestFailure.self, from: data))
                ?? QuestRequestFailure(error: "Tutorial reset is only available on a development server.")
        }
        return try JSONDecoder().decode(ResetTutorialQuestsResponse.self, from: data)
    }
}

nonisolated struct ResetTutorialQuestsResponse: Decodable, Sendable {
    let reset: Bool
}
#endif
