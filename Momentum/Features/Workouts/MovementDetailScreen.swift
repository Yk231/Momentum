import SwiftUI
import SwiftData
import Charts

/// One movement: progress chart, quick set logger, and the selected day's sets with PR badges.
struct MovementDetailScreen: View {
    @Bindable var movement: Movement
    /// The day sets are logged to (today, or a past day being back-filled).
    let day: Date
    @Environment(\.modelContext) private var context
    @AppStorage("weightUnit") private var unit: WeightUnit = .lb

    @State private var weightInput: Double?
    @State private var repsInput: Int?
    @State private var setFilter = 0   // 0 = all sets, 1–3 = that set only
    @State private var showingEdit = false
    @FocusState private var focusedField: Field?

    private enum Field { case weight, reps }

    var body: some View {
        // Snapshot once per render so indices and PR lookups line up.
        let sets = movement.sets
        // PRs are still judged against ALL history, not just this day.
        let prIndices = LiftMath.personalRecordIndices(in: sets.map(\.sample))
        let prIDs = Set(prIndices.map { sets[$0].persistentModelID })
        let daySets = sets
            .filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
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

                    SetScatter(sets: sets, unit: unit, setFilter: setFilter, highlightDay: day)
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

            Section(day.dayTitle) {
                if daySets.isEmpty {
                    Text("No sets logged on this day.")
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(daySets.enumerated()), id: \.element.persistentModelID) { index, set in
                    SetRow(number: index + 1, set: set,
                           isPR: prIDs.contains(set.persistentModelID), unit: unit)
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(daySets[index]) }
                }
            }
        }
        .navigationTitle(movement.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { showingEdit = true }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
        .sheet(isPresented: $showingEdit) {
            MovementFormSheet(routine: movement.routine, movement: movement)
        }
        .onAppear(perform: prefillFromLastSet)
    }

    private var canAdd: Bool {
        guard let weightInput, let repsInput else { return false }
        return weightInput >= 0 && repsInput > 0
    }

    private func addSet() {
        guard canAdd, let weightInput, let repsInput else { return }
        let earlierToday = movement.sets.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }.count
        let set = LiftSet(date: DayLogging.date(on: day, sequence: earlierToday),
                          reps: repsInput, weightKg: unit.toKg(weightInput))
        context.insert(set)
        set.movement = movement
        // Logging a set attaches the routine to this day, even if Start wasn't tapped.
        if let routine = movement.routine {
            WorkoutSession.ensure(for: routine, on: day, in: context)
        }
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
/// All sets are green except the highlighted day's, which are red.
struct SetScatter: View {
    let sets: [LiftSet]
    let unit: WeightUnit
    /// 0 = all sets; 1–3 = only that set number.
    var setFilter: Int = 0
    /// The day whose sets are drawn in red (the day being logged).
    var highlightDay: Date = .now

    private var highlightLabel: String { highlightDay.dayTitle }

    private struct Point: Identifiable {
        let id: PersistentIdentifier
        let day: Date
        let setNumber: Int
        let weight: Double
        let reps: Int
        let isHighlighted: Bool

        /// Every set from one day sits on the same vertical line (noon that day).
        var plotDate: Date { day.addingTimeInterval(12 * 3600) }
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
                              isHighlighted: calendar.isDate(day, inSameDayAs: highlightDay))
                    }
            }
            .filter { setFilter == 0 || $0.setNumber == setFilter }
            .sorted { !$0.isHighlighted && $1.isHighlighted } // highlighted day draws on top
    }

    var body: some View {
        let shown = points   // compute once per render
        VStack(alignment: .leading, spacing: 6) {
            // Hand-made legend: only the highlighted day needs explaining.
            if shown.contains(where: \.isHighlighted) {
                HStack(spacing: 4) {
                    Circle().fill(Color.red).frame(width: 8, height: 8)
                    Text(highlightLabel).font(.caption).foregroundStyle(.secondary)
                }
            }

            Chart(shown) { p in
                PointMark(x: .value("Date", p.plotDate),
                          y: .value("Weight", p.weight))
                    .foregroundStyle(p.isHighlighted ? Color.red : Color.green)
                    .symbolSize(by: .value("Reps", p.reps))
                    .opacity(0.85)
            }
            .chartSymbolSizeScale(range: 60...200)   // smallest → biggest dot
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxisLabel(unit.rawValue)
            .chartLegend(.hidden)   // the reps (size) legend isn't needed
        }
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
