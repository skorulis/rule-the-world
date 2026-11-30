import ASKCore
import Foundation

struct TodayRequest: HTTPRequest {
    typealias ResponseType = TodayResponse
    let endpoint = "api/today"
    let method = "GET"
    let params: [String: String] = [:]
    let body: Data? = nil
    let headers: [String: String] = [:]

    func decode(data: Data, response: URLResponse) throws -> TodayResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try TodayResponse.decoder().decode(TodayResponse.self, from: data)
    }
}

struct ClaimQuestRequest: HTTPRequest {
    typealias ResponseType = QuestClaimResponse
    let endpoint = "api/quests/claim"
    let method = "POST"
    let params: [String: String] = [:]
    let headers = ["Content-Type": "application/json"]
    let day: String
    let questId: String

    var body: Data? { try? JSONEncoder().encode(Payload(day: day, questId: questId)) }

    private struct Payload: Encodable {
        let day: String
        let questId: String
    }

    func decode(data: Data, response: URLResponse) throws -> QuestClaimResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw (try? JSONDecoder().decode(QuestRequestFailure.self, from: data))
                ?? QuestRequestFailure(error: "Couldn't claim the quest reward. Try again.")
        }
        return try TodayResponse.decoder().decode(QuestClaimResponse.self, from: data)
    }
}
