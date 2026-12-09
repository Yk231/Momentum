import Testing
import Foundation
@testable import VivaLift

/// The wire format must match the Anthropic Messages API exactly, or every request fails.
@MainActor
struct CoachProtocolTests {
    @Test func decodesToolUseResponse() throws {
        let json = """
        {"id":"msg_1","type":"message","role":"assistant","stop_reason":"tool_use",
         "content":[{"type":"text","text":"Let me check."},
                    {"type":"tool_use","id":"toolu_1","name":"get_weight_trend","input":{"days":14}},
                    {"type":"thinking","thinking":"..."}]}
        """
        let response = try JSONDecoder().decode(CoachResponse.self, from: Data(json.utf8))
        #expect(response.stopReason == "tool_use")
        #expect(response.content.count == 3)
        #expect(response.content[0] == .text("Let me check."))
        #expect(response.content[1] == .toolUse(id: "toolu_1", name: "get_weight_trend", input: ["days": 14]))
        #expect(response.content[2] == .unsupported)
    }

    @Test func encodesToolResultWithSnakeCaseKeys() throws {
        let message = CoachMessage(role: .user, content: [.toolResult(toolUseID: "toolu_1", content: "{}", isError: true)])
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(message)) as? [String: Any]
        let block = try #require((object?["content"] as? [[String: Any]])?.first)
        #expect(block["type"] as? String == "tool_result")
        #expect(block["tool_use_id"] as? String == "toolu_1")
        #expect(block["is_error"] as? Bool == true)
    }

    @Test func toolSchemasKeepTheirKeys() throws {
        // A snake_case key strategy would corrupt "minItems"; make sure we don't use one.
        let data = try JSONEncoder().encode(CoachPrompt.tools)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"input_schema\""))
        #expect(text.contains("\"minItems\""))
    }

    @Test func jsonValueAcceptsNumericStrings() {
        let input: JSONValue = ["days": "30"]
        #expect(input["days"]?.intValue == 30)
    }

    @Test func jsonValueDecodesSnakeCaseIntoStructs() throws {
        struct Item: Decodable { let servingDescription: String; let proteinG: Double }
        let value: JSONValue = ["serving_description": "1 egg", "protein_g": 6.3]
        let item = try value.decode(Item.self)
        #expect(item.servingDescription == "1 egg")
        #expect(item.proteinG == 6.3)
    }
}
