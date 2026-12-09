import SwiftUI
import SwiftData
import Charts

/// One movement: progress chart, quick set logger, and full history with PR badges.
import SwiftUI
import SwiftData
import Charts

/// One movement: progress chart, quick set logger, and today's sets with PR badges.
struct MovementDetailScreen: View {
    @Bindable var movement: Movement
    @Environment(\.modelContext) private var context
    @AppStorage("weightUnit") private var unit: WeightUnit = .lb

    @State private var weightInput: Double?
    @State private var repsInput: Int?
    @State private var setFilter = 0   // 0 = all sets, 1–3 = that set only
    @FocusState private var focusedField: Field?

    private enum Field { case weight, reps }

    var body: some View {
        // Snapshot once per render so indices and PR lookups line up.
        let sets = movement.sets
        // PRs are still judged against ALL history, not just today.
        let prIndices = LiftMath.personalRecordIndices(in: sets.map(\.sample))
        let prIDs = Set(prIndices.map { sets[$0].persistentModelID })
        let todaysSets = sets
            .filter { Calendar.current.isDateInToday($0.date) }
            .sorted { $0.date < $1.date }

        List {
            Section("Progress") {
                if sets.isEmpty {
                    Text("Log a set to start your chart.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Sets", selection: $setFilter) {
                        Text("All").tag(0)
                        Text("Set 1").tag(1)
                        Text("Set 2").tag(2)
                        Text("Set 3").tag(3)
                    }
                    .pickerStyle(.segmented)

                    SetScatter(sets: sets, unit: unit, setFilter: setFilter)
                        .frame(height: 220)
                        .padding(.vertical, 4)
                        .animation(.snappy, value: setFilter)
                }
            }

            Section {
                HStack(spacing: 12) {
                    TextField("Weight (\(unit.rawValue))", value: $weightInput, format: .number)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .weight)
                    Divider()
                    TextField("Reps", value: $repsInput, format: .number)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .reps)
                        .frame(maxWidth: 70)
                    Button("Add", action: addSet)
                        .buttonStyle(.borderedProminent)
                        .disabled(!canAdd)
                }
            } header: {
                Text("Log a set")
            } footer: {
                Text("Target: \(movement.targetSets) × \(movement.targetReps). Enter 0 for bodyweight.")
            }

            Section("Today") {
                if todaysSets.isEmpty {
                    Text("No sets logged today.")
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(todaysSets.enumerated()), id: \.element.persistentModelID) { index, set in
                    SetRow(number: index + 1, set: set,
                           isPR: prIDs.contains(set.persistentModelID), unit: unit)
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(todaysSets[index]) }
                }
            }
        }
        .navigationTitle(movement.name)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
        .onAppear(perform: prefillFromLastSet)
    }

    private var canAdd: Bool {
        guard let weightInput, let repsInput else { return false }
        return weightInput >= 0 && repsInput > 0
    }

    private func addSet() {
        guard canAdd, let weightInput, let repsInput else { return }
        let set = LiftSet(date: .now, reps: repsInput, weightKg: unit.toKg(weightInput))
        context.insert(set)
        set.movement = movement
        // Keep the inputs: the next set is usually the same weight.
    }

    private func prefillFromLastSet() {
        guard weightInput == nil, let last = movement.lastSet else { return }
        weightInput = (unit.fromKg(last.weightKg) * 10).rounded() / 10
        repsInput = last.reps
    }
}


// MARK: Progress Chart ----
/// Each logged set as a dot: date on X, weight on Y, dot size = reps.
/// Past sets are colored by set number (1–3); today's sets are red.
struct SetScatter: View {
    let sets: [LiftSet]
    let unit: WeightUnit
    /// 0 = all sets; 1–3 = only that set number.
    var setFilter: Int = 0

    private struct Point: Identifiable {
        let id: PersistentIdentifier
        let day: Date
        let setNumber: Int
        let weight: Double
        let reps: Int
        let isToday: Bool
        var category: String { isToday ? "Today" : "Set \(setNumber)" }

        /// Nudges sets 1–3 slightly apart within the day so equal weights don't stack exactly.
        var plotDate: Date { day.addingTimeInterval(Double(12 + (setNumber - 2) * 4) * 3600) }
    }

    private var points: [Point] {
        let calendar = Calendar.current
        return Dictionary(grouping: sets) { calendar.startOfDay(for: $0.date) }
            .flatMap { day, daySets in
                daySets.sorted { $0.date < $1.date }
                    .prefix(3)
                    .enumerated()
                    .map { index, set in
                        Point(id: set.persistentModelID,
                              day: day,
                              setNumber: index + 1,
                              weight: unit.fromKg(set.weightKg),
                              reps: set.reps,
                              isToday: calendar.isDateInToday(day))
                    }
            }
            .filter { setFilter == 0 || $0.setNumber == setFilter }
            .sorted { !$0.isToday && $1.isToday } // today draws on top
    }

    var body: some View {
        Chart(points) { p in
            PointMark(x: .value("Date", p.plotDate),
                      y: .value("Weight", p.weight))
                .foregroundStyle(by: .value("Set", p.category))
                .symbolSize(by: .value("Reps", p.reps))
                .opacity(0.85)
        }
        .chartForegroundStyleScale([
            "Set 1": Color.green,
            "Set 2": Color.blue,
            "Set 3": Color.orange,
            "Today": Color.red
        ])
        .chartSymbolSizeScale(range: 60...200)   // smallest → biggest dot
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(unit.rawValue)
        .chartLegend(position: .top)
    }
}

// MARK: Set Rows ----
struct SetRow: View {
    let number: Int
    let set: LiftSet
    let isPR: Bool
    let unit: WeightUnit

    var body: some View {
        HStack {
            Text("Set \(number)")
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .leading)
            Text("\(unit.fromKg(set.weightKg), format: .number.precision(.fractionLength(0...1))) \(unit.rawValue) × \(set.reps)")
                .monospacedDigit()
            Spacer()
            if isPR {
                Label("PR", systemImage: "trophy.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.orange)
            }
        }
    }
}
