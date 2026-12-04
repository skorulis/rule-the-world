import ASKCore
import Foundation

struct TutorialQuestRequest: HTTPRequest {
    typealias ResponseType = TutorialQuestResponse
    let endpoint = "api/tutorial-quests"
    let method = "GET"
    let params: [String: String] = [:]
    let body: Data? = nil
    let headers: [String: String] = [:]

    func decode(data: Data, response: URLResponse) throws -> TutorialQuestResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(TutorialQuestResponse.self, from: data)
    }
}

struct ClaimTutorialQuestRequest: HTTPRequest {
    typealias ResponseType = TutorialQuestClaimResponse
    let endpoint = "api/tutorial-quests/claim"
    let method = "POST"
    let params: [String: String] = [:]
    let headers = ["Content-Type": "application/json"]
    let questId: Int

    var body: Data? { try? JSONEncoder().encode(Payload(questId: questId)) }

    private struct Payload: Encodable {
        let questId: Int
    }

    func decode(data: Data, response: URLResponse) throws -> TutorialQuestClaimResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw (try? JSONDecoder().decode(QuestRequestFailure.self, from: data))
                ?? QuestRequestFailure(error: "Couldn't claim the tutorial reward. Try again.")
        }
        return try JSONDecoder().decode(TutorialQuestClaimResponse.self, from: data)
    }
}
