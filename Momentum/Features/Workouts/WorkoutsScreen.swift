import SwiftUI
import SwiftData

/// Workouts tab: routine folders (Push / Pull / Legs …).
struct WorkoutsScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Routine.order) private var routines: [Routine]
    @AppStorage("didSeedRoutines") private var didSeed = false

    @State private var showingNewRoutine = false
    @State private var newRoutineName = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(routines) { routine in
                    NavigationLink(value: routine) {
                        RoutineRow(routine: routine)
                    }
                }
                .onDelete(perform: delete)
                .onMove(perform: move)
            }
            .overlay {
                if routines.isEmpty {
                    ContentUnavailableView("No routines", systemImage: "folder",
                                           description: Text("Tap the folder button to create one."))
                }
            }
            .navigationTitle("Workouts")
            .navigationDestination(for: Routine.self) { RoutineDetailScreen(routine: $0) }
            .navigationDestination(for: Movement.self) { MovementDetailScreen(movement: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingNewRoutine = true } label: { Image(systemName: "folder.badge.plus") }
                        .accessibilityLabel("New routine")
                }
            }
            .alert("New routine", isPresented: $showingNewRoutine) {
                TextField("Name (e.g. Upper)", text: $newRoutineName)
                Button("Cancel", role: .cancel) { newRoutineName = "" }
                Button("Create", action: addRoutine)
            }
            .task { seedIfNeeded() }
        }
    }

    private func addRoutine() {
        let name = newRoutineName.trimmingCharacters(in: .whitespaces)
        newRoutineName = ""
        guard !name.isEmpty else { return }
        context.insert(Routine(name: name, order: routines.count))
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets { context.delete(routines[index]) }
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
    WorkoutsScreen()
        .modelContainer(for: AppSchema.models, inMemory: true)
}
