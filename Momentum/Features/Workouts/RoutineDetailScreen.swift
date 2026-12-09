import SwiftUI
import SwiftData

/// Inside a routine folder: its ordered list of movements.
struct RoutineDetailScreen: View {
    @Bindable var routine: Routine
    @Environment(\.modelContext) private var context
    @State private var showingAdd = false

    var body: some View {
        List {
            Section {
                ForEach(routine.orderedMovements) { movement in
                    NavigationLink(value: movement) {
                        MovementRow(movement: movement)
                    }
                }
                .onDelete(perform: delete)
                .onMove(perform: move)
            } footer: {
                if !routine.movements.isEmpty {
                    Text("Tap a movement to log sets and see your progress.")
                }
            }
        }
        .overlay {
            if routine.movements.isEmpty {
                ContentUnavailableView("No movements", systemImage: "dumbbell",
                                       description: Text("Tap + to add one."))
            }
        }
        .navigationTitle(routine.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .primaryAction) {
                Button { showingAdd = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add movement")
            }
        }
        .sheet(isPresented: $showingAdd) {
            AddMovementSheet(routine: routine)
        }
    }

    private func delete(at offsets: IndexSet) {
        let ordered = routine.orderedMovements
        for index in offsets { context.delete(ordered[index]) }
        renumber(ordered.enumerated().filter { !offsets.contains($0.offset) }.map(\.element))
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = routine.orderedMovements
        ordered.move(fromOffsets: source, toOffset: destination)
        renumber(ordered)
    }

    private func renumber(_ movements: [Movement]) {
        for (index, movement) in movements.enumerated() { movement.order = index }
    }
}

struct MovementRow: View {
    let movement: Movement
    @AppStorage("weightUnit") private var unit: WeightUnit = .lb

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(movement.name).font(.body.weight(.medium))
            HStack {
                Text("\(movement.targetSets) × \(movement.targetReps)")
                if let last = movement.lastSet {
                    Text("·")
                    Text("last \(unit.fromKg(last.weightKg), format: .number.precision(.fractionLength(0...1))) \(unit.rawValue) × \(last.reps)")
                        .monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct AddMovementSheet: View {
    let routine: Routine
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var targetSets = 3
    @State private var targetReps = "8–12"

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Movement name (e.g. Cable Fly)", text: $name)
                Stepper("Target sets: \(targetSets)", value: $targetSets, in: 1...10)
                TextField("Target reps (e.g. 8–12)", text: $targetReps)
            }
            .navigationTitle("Add to \(routine.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: save).disabled(trimmedName.isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        let movement = Movement(name: trimmedName, order: routine.movements.count,
                                targetSets: targetSets, targetReps: targetReps)
        context.insert(movement)
        movement.routine = routine
        dismiss()
    }
}
