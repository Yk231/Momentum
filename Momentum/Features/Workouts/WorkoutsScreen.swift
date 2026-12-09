import SwiftUI
import SwiftData

/// Workouts tab: the selected day's workout, then routine folders (Push / Pull / Legs …).
/// The day is shared with Home and Diet, so picking a past day lets you back-fill it.
struct WorkoutsScreen: View {
    @Binding var day: Date

    @Environment(\.modelContext) private var context
    @Query(sort: \Routine.order) private var routines: [Routine]
    @Query private var sessions: [WorkoutSession]
    @AppStorage("didSeedRoutines") private var didSeed = false

    @State private var showingNewRoutine = false
    @State private var newRoutineName = ""
    @State private var renaming: Routine?
    @State private var renameText = ""
    @State private var pendingDelete: Routine?

    private var daySessions: [WorkoutSession] {
        sessions
            .filter { Calendar.current.isDate($0.day, inSameDayAs: day) && $0.routine != nil }
            .sorted { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(day.dayTitle) {
                    if daySessions.isEmpty {
                        Text("No workout yet. Open a routine and tap Start.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(daySessions) { session in
                        if let routine = session.routine {
                            NavigationLink(value: routine) {
                                Label(routine.name, systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(.primary)
                            }
                            .contextMenu {
                                // Detaches the routine from this day; logged sets are kept.
                                Button("Remove from this day", systemImage: "minus.circle", role: .destructive) {
                                    context.delete(session)
                                }
                            }
                        }
                    }
                }

                Section("Routines") {
                    ForEach(routines) { routine in
                        NavigationLink(value: routine) {
                            RoutineRow(routine: routine)
                        }
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") { startRenaming(routine) }
                            Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = routine }
                        }
                    }
                    // No .onDelete: it would bring back swipe-to-delete. Edit mode is for reordering.
                    .onMove(perform: move)
                }
            }
            .overlay {
                if routines.isEmpty {
                    ContentUnavailableView("No routines", systemImage: "figure.strengthtraining.traditional",
                                           description: Text("Tap the folder button to create one."))
                }
            }
            .navigationTitle("Workouts")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Routine.self) { RoutineDetailScreen(routine: $0, day: day) }
            .navigationDestination(for: Movement.self) { MovementDetailScreen(movement: $0, day: day) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .principal) { DayNavigator(day: $day) }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingNewRoutine = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("New routine")
                }
            }
            .alert("New routine", isPresented: $showingNewRoutine) {
                TextField("Name (e.g. Upper)", text: $newRoutineName)
                Button("Cancel", role: .cancel) { newRoutineName = "" }
                Button("Create", action: addRoutine)
            }
            .alert("Rename routine", isPresented: isRenaming) {
                TextField("Name", text: $renameText)
                Button("Cancel", role: .cancel) { renaming = nil }
                Button("Save", action: saveRename)
            }
            .confirmationDialog("Delete \(pendingDelete?.name ?? "routine")?",
                                isPresented: isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let pendingDelete { context.delete(pendingDelete) }
                    pendingDelete = nil
                }
            } message: {
                Text("This also deletes its movements and every set logged for them.")
            }
            .task { seedIfNeeded() }
        }
    }

    // MARK: - Actions

    private var isRenaming: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    private var isConfirmingDelete: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func startRenaming(_ routine: Routine) {
        renameText = routine.name
        renaming = routine
    }

    private func saveRename() {
        let name = renameText.trimmingCharacters(in: .whitespaces)
        if let renaming, !name.isEmpty { renaming.name = name }
        renaming = nil
    }

    private func addRoutine() {
        let name = newRoutineName.trimmingCharacters(in: .whitespaces)
        newRoutineName = ""
        guard !name.isEmpty else { return }
        context.insert(Routine(name: name, order: routines.count))
    }

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = routines
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, routine) in reordered.enumerated() { routine.order = index }
    }

    /// First launch only: create Push / Pull / Legs with common movements.
    private func seedIfNeeded() {
        guard !didSeed else { return }
        didSeed = true
        guard routines.isEmpty else { return }

        for (routineIndex, template) in RoutineTemplate.defaults.enumerated() {
            let routine = Routine(name: template.name, order: routineIndex)
            context.insert(routine)
            for (movementIndex, name) in template.movements.enumerated() {
                let movement = Movement(name: name, order: movementIndex)
                context.insert(movement)
                movement.routine = routine
            }
        }
    }
}

private struct RoutineTemplate {
    let name: String
    let movements: [String]

    static let defaults = [
        RoutineTemplate(name: "Push", movements: ["Bench Press", "Overhead Press", "Incline Dumbbell Press",
                                                  "Lateral Raise", "Triceps Pushdown"]),
        RoutineTemplate(name: "Pull", movements: ["Pull-Up", "Barbell Row", "Lat Pulldown",
                                                  "Face Pull", "Barbell Curl"]),
        RoutineTemplate(name: "Legs", movements: ["Back Squat", "Romanian Deadlift", "Leg Press",
                                                  "Leg Curl", "Standing Calf Raise"]),
    ]
}

struct RoutineRow: View {
    let routine: Routine

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name).font(.headline)
                Group {
                    if let last = routine.lastTrained {
                        Text("\(routine.movements.count) movements · last trained \(last, format: .relative(presentation: .named))")
                    } else {
                        Text("\(routine.movements.count) movements · not trained yet")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: routine.symbol).foregroundStyle(.green)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    WorkoutsScreen(day: .constant(Date.now.startOfDay))
        .modelContainer(for: AppSchema.models, inMemory: true)
}
