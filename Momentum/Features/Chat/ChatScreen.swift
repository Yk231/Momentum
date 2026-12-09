import SwiftUI
import SwiftData

/// AI coach: tool calling over on-device data. See CLAUDE.md → "AI coach design".
struct ChatScreen: View {
    @Environment(\.modelContext) private var context
    @AppStorage("weightUnit") private var unit: WeightUnit = .lb
    @AppStorage("biologicalSex") private var sex: BiologicalSex = .unspecified

    @State private var model = ChatViewModel()
    @State private var draft = ""
    @State private var showingSettings = false
    @FocusState private var inputFocused: Bool

    private static let suggestions = [
        "How's my weight trending this month?",
        "Am I hitting my protein?",
        "Log 3 eggs and 2 slices of toast for breakfast",
        "Make me a 4-day upper/lower split",
        "Set my calories for a lean bulk",
    ]

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if model.items.isEmpty { emptyState }
                        ForEach(model.items) { item in
                            row(for: item).id(item.id)
                        }
                        if model.isThinking {
                            ProgressView().padding(.leading, 8).id("thinking")
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.items.count) { scrollToBottom(proxy) }
                .onChange(of: model.isThinking) { scrollToBottom(proxy) }
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Coach settings")
                }
            }
            .sheet(isPresented: $showingSettings) {
                CoachSettingsSheet(sex: $sex, canClear: !model.items.isEmpty) { model.clear() }
            }
        }
    }

    // MARK: - Rows

    @ViewBuilder
    private func row(for item: ChatViewModel.Item) -> some View {
        switch item.kind {
        case .user(let text):
            Text(text)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .foregroundStyle(.white)
                .background(Color.green, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 48)
        case .assistant(let text):
            Text(Self.markdown(text))
                .textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 48)
        case .activity(let text):
            Label(text, systemImage: "sparkle.magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .proposal(let proposal):
            ProposalCard(proposal: proposal,
                         status: model.statuses[proposal.id] ?? .pending,
                         unit: unit,
                         onSave: { model.save(proposal, context: context) },
                         onDismiss: { model.dismiss(proposal) })
        case .error(let text):
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.orange)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ask about your progress, log food in plain English, or get a plan.")
                .foregroundStyle(.secondary)
            ForEach(Self.suggestions, id: \.self) { suggestion in
                Button(suggestion) { submit(suggestion) }
                    .buttonStyle(.bordered)
                    .tint(.green)
            }
            Text("The coach sees summaries of your logs, never your photos.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.top, 8)
    }

    // MARK: - Input

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Message your coach", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($inputFocused)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            Button { submit(draft) } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isThinking)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func submit(_ text: String) {
        draft = ""
        Task { await model.send(text, context: context, unit: unit, sex: sex) }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation {
            if model.isThinking {
                proxy.scrollTo("thinking", anchor: .bottom)
            } else if let last = model.items.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    /// Bold/italic/inline code only; falls back to plain text if parsing fails.
    private static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text,
                               options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

#Preview {
    ChatScreen()
        .modelContainer(for: AppSchema.models, inMemory: true)
}
