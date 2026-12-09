import SwiftUI
import SwiftData

/// Inside a routine folder: start it for the selected day, and its ordered list of movements.
struct RoutineDetailScreen: View {
    @Bindable var routine: Routine
    /// The day workouts are being logged for (shared with the Workouts tab's day switcher).
    let day: Date

    @Environment(\.modelContext) private var context
    @State private var showingAdd = false
    @State private var editingMovement: Movement?
    @State private var showingRename = false
    @State private var renameText = ""
    @State private var pendingDelete: Movement?

    private var session: WorkoutSession? {
        routine.sessions.first { Calendar.current.isDate($0.day, inSameDayAs: day) }
    }

    var body: some View {
        List {
            Section {
                if let session {
                    HStack {
                        Label("On \(day.dayTitle.lowercasedIfRelative)", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Spacer()
                        Button("Remove", role: .destructive) { context.delete(session) }
                            .font(.subheadline)
                            .buttonStyle(.borderless)
                    }
                } else {
                    Button {
                        WorkoutSession.ensure(for: routine, on: day, in: context)
                    } label: {
                        Label("Start \(routine.name) for \(day.dayTitle.lowercasedIfRelative)", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            } footer: {
                if session != nil {
                    Text("Sets you log in this routine are saved to \(day.dayTitle.lowercasedIfRelative). Removing it from the day keeps your sets.")
                }
            }

            Section {
                ForEach(routine.orderedMovements) { movement in
                    NavigationLink(value: movement) {
                        MovementRow(movement: movement)
                    }
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { editingMovement = movement }
                            .foregroundStyle(.black)
                            .opacity(0.7)
                        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = movement }
                            .foregroundStyle(.red)
                    }
                }
                // No .onDelete: it would bring back swipe-to-delete. Edit mode is for reordering.
                .onMove(perform: move)
            } header: {
                Text("Movements")
            } footer: {
                if !routine.movements.isEmpty {
                    Text("Tap a movement to log sets. Press and hold to edit or delete it.")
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
            MovementFormSheet(routine: routine, movement: nil)
        }
        .sheet(item: $editingMovement) { movement in
            MovementFormSheet(routine: routine, movement: movement)
        }
        .confirmationDialog("Delete \(pendingDelete?.name ?? "movement")?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let pendingDelete { delete(pendingDelete) }
                pendingDelete = nil
            }
        } message: {
            Text("This also deletes every set logged for it.")
        }
        .alert("Rename routine", isPresented: $showingRename) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = renameText.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { routine.name = name }
            }
        }
    }

    private func delete(_ movement: Movement) {
        context.delete(movement)
        renumber(routine.orderedMovements.filter { $0.persistentModelID != movement.persistentModelID })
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

private extension String {
    /// "Today" → "today", "Yesterday" → "yesterday"; dates are left alone.
    var lowercasedIfRelative: String {
        self == "Today" || self == "Yesterday" ? lowercased() : self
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

/// Adds a movement (`movement == nil`) or edits an existing one's name and targets.
struct MovementFormSheet: View {
    let routine: Routine?
    let movement: Movement?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var targetSets: Int
    @State private var targetReps: String

    init(routine: Routine?, movement: Movement?) {
        self.routine = routine
        self.movement = movement
        _name = State(initialValue: movement?.name ?? "")
        _targetSets = State(initialValue: movement?.targetSets ?? 3)
        _targetReps = State(initialValue: movement?.targetReps ?? "8–12")
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var trimmedReps: String { targetReps.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Movement name (e.g. Cable Fly)", text: $name)
                Stepper("Target sets: \(targetSets)", value: $targetSets, in: 1...10)
                TextField("Target reps (e.g. 8–12)", text: $targetReps)
            }
            .navigationTitle(movement == nil ? "Add to \(routine?.name ?? "routine")" : "Edit movement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(movement == nil ? "Add" : "Save", action: save)
                        .disabled(trimmedName.isEmpty || trimmedReps.isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        if let movement {
            movement.name = trimmedName
            movement.targetSets = targetSets
            movement.targetReps = trimmedReps
        } else if let routine {
            let movement = Movement(name: trimmedName, order: routine.movements.count,
                                    targetSets: targetSets, targetReps: trimmedReps)
            context.insert(movement)
            movement.routine = routine
        }
        dismiss()
    }
}
