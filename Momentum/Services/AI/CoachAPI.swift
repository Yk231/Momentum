import Foundation

// Wire types for the coach proxy. The Worker forwards these to the Anthropic Messages API
// unchanged, so they mirror its shapes. Explicit CodingKeys (not a snake_case strategy)
// because a key strategy would also rewrite the keys inside JSON schemas.

struct CoachMessage: Codable, Equatable {
    enum Role: String, Codable { case user, assistant }

    var role: Role
    var content: [ContentBlock]
}

enum ContentBlock: Codable, Equatable {
    case text(String)
    case toolUse(id: String, name: String, input: JSONValue)
    case toolResult(toolUseID: String, content: String, isError: Bool)
    /// Block types the app doesn't use (e.g. thinking). Dropped before re-sending history.
    case unsupported

    private enum CodingKeys: String, CodingKey {
        case type, text, id, name, input, content
        case toolUseID = "tool_use_id"
        case isError = "is_error"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(String.self, forKey: .type) {
        case "text":
            self = .text(try container.decode(String.self, forKey: .text))
        case "tool_use":
            self = .toolUse(id: try container.decode(String.self, forKey: .id),
                            name: try container.decode(String.self, forKey: .name),
                            input: try container.decodeIfPresent(JSONValue.self, forKey: .input) ?? [:])
        default:
            self = .unsupported
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text(let text):
            try container.encode("text", forKey: .type)
            try container.encode(text, forKey: .text)
        case .toolUse(let id, let name, let input):
            try container.encode("tool_use", forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(name, forKey: .name)
            try container.encode(input, forKey: .input)
        case .toolResult(let toolUseID, let content, let isError):
            try container.encode("tool_result", forKey: .type)
            try container.encode(toolUseID, forKey: .toolUseID)
            try container.encode(content, forKey: .content)
            if isError { try container.encode(true, forKey: .isError) }
        case .unsupported:
            throw EncodingError.invalidValue(self, .init(codingPath: encoder.codingPath,
                                                         debugDescription: "Unsupported blocks must be filtered out"))
        }
    }

    var isSupported: Bool { self != .unsupported }
}

struct ToolDefinition: Encodable {
    let name: String
    let description: String
    let inputSchema: JSONValue

    private enum CodingKeys: String, CodingKey {
        case name, description
        case inputSchema = "input_schema"
    }
}

/// Model and max_tokens are pinned in the Worker, so the app can't be used to pick them.
struct CoachRequest: Encodable {
    let system: String
    let messages: [CoachMessage]
    let tools: [ToolDefinition]
}

struct CoachResponse: Decodable {
    let content: [ContentBlock]
    let stopReason: String?

    private enum CodingKeys: String, CodingKey {
        case content
        case stopReason = "stop_reason"
    }
}

enum CoachError: LocalizedError {
    case notConfigured
    case badResponse
    case http(status: Int)
    case tooManyToolRounds

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "The coach isn't connected yet. Set the proxy URL and app token in CoachConfig.swift."
        case .badResponse:
            "The coach sent back something unexpected. Try again."
        case .http(let status) where status == 429:
            "Too many messages in a short time. Wait a minute and try again."
        case .http(let status):
            "The coach is unavailable right now (error \(status))."
        case .tooManyToolRounds:
            "The coach got stuck looking things up. Try rephrasing."
        }
    }
}

/// Talks to our Cloudflare Worker. The Anthropic API key lives only in the Worker.
struct CoachClient {
    var endpoint: URL = CoachConfig.proxyURL
    var appToken: String = CoachConfig.appToken
    var session: URLSession = .shared

    func send(_ request: CoachRequest) async throws -> CoachResponse {
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 90
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(appToken, forHTTPHeaderField: "X-VivaLift-Token")
        urlRequest.httpBody = try JSONEncoder().encode(request)

        let (data, response) = try await session.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else { throw CoachError.badResponse }
        guard (200..<300).contains(http.statusCode) else { throw CoachError.http(status: http.statusCode) }

        do {
            return try JSONDecoder().decode(CoachResponse.self, from: data)
        } catch {
            throw CoachError.badResponse
        }
    }
}
