import SwiftUI

struct CoachSettingsSheet: View {
    @Binding var sex: BiologicalSex
    let canClear: Bool
    let onClear: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("Clear conversation", role: .destructive) {
                        onClear()
                        dismiss()
                    }
                    .disabled(!canClear)
                } footer: {
                    Text("The coach receives summaries of your weight, food and training logs. Progress photos never leave your phone.")
                }
            }
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}
