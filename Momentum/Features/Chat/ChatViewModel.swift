import Foundation
import SwiftData
import Observation

/// Runs the tool-calling loop: send → model asks for tools → Swift runs them → send results →
/// repeat until the model answers in text. The conversation lives in memory for this session.
@Observable
final class ChatViewModel {
    struct Item: Identifiable {
        enum Kind {
            case user(String)
            case assistant(String)
            case activity(String)
            case proposal(CoachProposal)
            case error(String)
        }
        let id = UUID()
        let kind: Kind
    }

    private(set) var items: [Item] = []
    private(set) var statuses: [UUID: ProposalStatus] = [:]
    private(set) var isThinking = false

    /// Full API history, including tool calls and results the UI doesn't show.
    private var history: [CoachMessage] = []
    /// Saves and dismissals since the last message, so the model knows what actually happened.
    private var pendingNotes: [String] = []

    private let client: CoachClient
    static let maxToolRounds = 6
    /// Oldest turns are dropped past this to bound request size and cost.
    static let maxHistoryMessages = 40

    init(client: CoachClient = CoachClient()) {
        self.client = client
    }

    func send(_ text: String, context: ModelContext, unit: WeightUnit, sex: BiologicalSex) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }
        items.append(Item(kind: .user(trimmed)))

        guard CoachConfig.isConfigured else {
            items.append(Item(kind: .error(CoachError.notConfigured.localizedDescription)))
            return
        }

        let checkpoint = history.count
        var blocks = pendingNotes.map { ContentBlock.text("[App note] \($0)") }
        blocks.append(.text(trimmed))
        history.append(CoachMessage(role: .user, content: blocks))
        let notesBeingSent = pendingNotes
        pendingNotes = []

        isThinking = true
        defer { isThinking = false }

        let toolbox = CoachToolbox(context: context, unit: unit, sex: sex)
        let system = CoachPrompt.system(now: .now, unit: unit, sex: sex)

        do {
            for _ in 0..<Self.maxToolRounds {
                trimHistory()
                let response = try await client.send(CoachRequest(system: system, messages: history, tools: CoachPrompt.tools))
                let content = response.content.filter(\.isSupported)
                guard !content.isEmpty else { return }
                history.append(CoachMessage(role: .assistant, content: content))

                var toolResults: [ContentBlock] = []
                for block in content {
                    switch block {
                    case .text(let text) where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
                        items.append(Item(kind: .assistant(text)))
                    case .toolUse(let id, let name, let input):
                        let outcome = toolbox.run(name: name, input: input)
                        items.append(Item(kind: .activity(outcome.activity)))
                        if let proposal = outcome.proposal {
                            statuses[proposal.id] = .pending
                            items.append(Item(kind: .proposal(proposal)))
                        }
                        toolResults.append(.toolResult(toolUseID: id, content: outcome.content, isError: outcome.isError))
                    default:
                        break
                    }
                }

                // Every tool_use must be answered before the model can continue.
                guard !toolResults.isEmpty else { return }
                history.append(CoachMessage(role: .user, content: toolResults))
            }
            throw CoachError.tooManyToolRounds
        } catch {
            // Roll back so history never ends mid-exchange (e.g. a tool_use with no result),
            // which the API would reject on the next message.
            history.removeSubrange(checkpoint...)
            pendingNotes = notesBeingSent + pendingNotes
            items.append(Item(kind: .error(error.localizedDescription)))
        }
    }

    func save(_ proposal: CoachProposal, context: ModelContext) {
        guard statuses[proposal.id] == .pending else { return }
        pendingNotes.append(proposal.save(in: context))
        statuses[proposal.id] = .saved
    }

    func dismiss(_ proposal: CoachProposal) {
        guard statuses[proposal.id] == .pending else { return }
        pendingNotes.append(proposal.dismissedNote)
        statuses[proposal.id] = .dismissed
    }

    func clear() {
        guard !isThinking else { return }
        items = []
        statuses = [:]
        history = []
        pendingNotes = []
    }

    /// Drops the oldest messages, then keeps dropping until history starts with a plain user
    /// message (never an orphaned tool_result, which the API rejects).
    private func trimHistory() {
        guard history.count > Self.maxHistoryMessages else { return }
        history.removeFirst(history.count - Self.maxHistoryMessages)
        while let first = history.first, !first.isPlainUserMessage {
            history.removeFirst()
        }
    }
}

private extension CoachMessage {
    var isPlainUserMessage: Bool {
        role == .user && content.allSatisfy { if case .text = $0 { true } else { false } }
    }
}
