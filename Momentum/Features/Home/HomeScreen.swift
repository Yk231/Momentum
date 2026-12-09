import SwiftUI
import SwiftData

struct HomeScreen: View {
    @Binding var selectedTab: AppTab
    @Binding var selectedDate: Date
    @Binding var showCalendar: Bool

    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query private var foods: [FoodEntry]
    @Query private var liftSets: [LiftSet]
    @Query private var photos: [ProgressPhoto]
    @Query private var sessions: [WorkoutSession]
    @Query(sort: \Goal.updatedAt, order: .reverse) private var goals: [Goal]

    @AppStorage("weightUnit") private var unit: WeightUnit = .lb
    @State private var showingAddWeight = false

    private let calendar = ActivityStats.sundayFirstCalendar

    /// Any log of any kind counts toward the week strip and streak.
    private var activity: ActivityStats {
        ActivityStats(dates: weights.map(\.date) + foods.map(\.date) + liftSets.map(\.date) + photos.map(\.date),
                      calendar: calendar)
    }

    private var isViewingToday: Bool { calendar.isDateInToday(selectedDate) }

    // In-memory filtering is fine for an MVP; switch to #Predicate queries as data grows.
    private var dayFoods: [FoodEntry] { foods.filter { calendar.isDate($0.date, inSameDayAs: selectedDate) } }
    private var daySets: [LiftSet] { liftSets.filter { calendar.isDate($0.date, inSameDayAs: selectedDate) } }
    private var daySessions: [WorkoutSession] { sessions.filter { calendar.isDate($0.day, inSameDayAs: selectedDate) } }

    /// Weigh-ins up to the end of the selected day, so a past day shows what you weighed then.
    private var weightsAsOfDay: [WeightEntry] {
        guard let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: selectedDate))
        else { return weights }
        return weights.filter { $0.date < end }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {

                    WeekStreakHeader(activity: activity, selectedDate: $selectedDate)

                    NutritionCard(totals: dayFoods.totals,
                                  targets: MacroTargets(goal: goals.first),
                                  hasCustomGoal: goals.first != nil) {
                        selectedTab = .diet
                    }

                    TrainingCard(sets: daySets, sessions: daySessions, unit: unit) {
                        selectedTab = .workouts
                    }

                    BodyWeightCard(entries: weightsAsOfDay, unit: unit, day: selectedDate) {
                        showingAddWeight = true
                    }

                    PhotoGalleryCard(day: selectedDate)
                }
                .padding()
            }
            .safeAreaInset(edge: .top) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(selectedDate.dayTitle)
                                .font(.largeTitle.bold())
                            Button { showCalendar = true } label: {
                                Image(systemName: "calendar")
                                    .font(.title2)
                            }
                            .accessibilityLabel("Pick a day")
                            Spacer()
                        }
                        .padding(20)
                        .background(.bar)
            }
            .background(Color(.systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingAddWeight) {
                AddWeightSheet(date: isViewingToday ? .now : selectedDate)
            }
            .sheet(isPresented: $showCalendar) {
                CalendarSheet(selectedDate: $selectedDate)
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

// MARK: - Week strip + streak

struct WeekStreakHeader: View {
    let activity: ActivityStats
    @Binding var selectedDate: Date

    var body: some View {
        let cal = activity.calendar
        let week = activity.week(containing: selectedDate)
        let symbols = cal.veryShortWeekdaySymbols // Sunday-first for Gregorian
        let streak = activity.currentStreak()     // always counts back from today

        HStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                    let isFuture = day > .now
                    Button { selectedDate = cal.startOfDay(for: day) } label: {
                        DayDot(label: symbols[index],
                               isLogged: activity.isLogged(day),
                               isToday: cal.isDateInToday(day),
                               isSelected: cal.isDate(day, inSameDayAs: selectedDate))
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isFuture)
                    .opacity(isFuture ? 0.4 : 1)
                }
            }
            StreakFlame(count: streak)
        }
        .card()
        .sensoryFeedback(.selection, trigger: selectedDate)
    }
}

struct DayDot: View {
    let label: String
    let isLogged: Bool
    let isToday: Bool
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            Text(label)
                .font(.caption.weight(isSelected ? .bold : .regular))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)

            ZStack {
                if isLogged {
                    Circle().fill(Color.green)
                    Image(systemName: "checkmark")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                } else {
                    Circle().strokeBorder(isToday ? Color.green : Color.secondary.opacity(0.35), lineWidth: 2)
                }
            }
            .frame(width: 28, height: 28)
            .overlay(
                Circle()
                    .strokeBorder(Color.primary, lineWidth: 2)
                    .padding(-4)
                    .opacity(isSelected ? 1 : 0)
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(isLogged ? "logged" : "not logged")\(isToday ? ", today" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
struct StreakFlame: View {
    let count: Int
    private var isLit: Bool { count > 0 }

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "flame.fill")
                .font(.title2)
                .grayscale(isLit ? 0 : 1)
                .opacity(isLit ? 1 : 0.35)
                .foregroundStyle(isLit ? Color.orange : Color.secondary)
            Text("\(count)")
                .font(.caption.bold())
                .monospacedDigit()
                .foregroundStyle(isLit ? Color.orange : Color.secondary)
        }
        .frame(minWidth: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLit ? "\(count)-day streak" : "No active streak")
    }
}

// MARK: - Nutrition card

struct NutritionCard: View {
    let totals: NutritionFacts
    let targets: MacroTargets
    let hasCustomGoal: Bool
    let onLog: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(title: "Nutrition", systemImage: "fork.knife", actionTitle: "Log food", action: onLog)

            HStack(spacing: 20) {
                CalorieRing(eaten: totals.calories, goal: targets.calories)

                VStack(spacing: 10) {
                    MacroBar(name: "Protein", value: totals.protein, goal: targets.protein, color: .blue)
                    MacroBar(name: "Carbs", value: totals.carbs, goal: targets.carbs, color: .orange)
                    MacroBar(name: "Fat", value: totals.fat, goal: targets.fat, color: .pink)
                }
            }

            if !hasCustomGoal {
                Text("Using default targets — set yours in the Diet tab.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

struct CalorieRing: View {
    let eaten: Double
    let goal: Double

    private var progress: Double { goal > 0 ? min(eaten / goal, 1) : 0 }
    private var remaining: Int { Int((goal - eaten).rounded()) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.green.opacity(0.15), lineWidth: 12)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(remaining < 0 ? Color.red : Color.green,
                        style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text("\(abs(remaining))")
                    .font(.title3.bold())
                    .monospacedDigit()
                Text(remaining >= 0 ? "kcal left" : "kcal over")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 110, height: 110)
        .animation(.easeOut, value: progress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(eaten)) of \(Int(goal)) calories eaten")
    }
}

struct MacroBar: View {
    let name: String
    let value: Double
    let goal: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(.caption.weight(.medium))
                Spacer()
                Text("\(Int(value.rounded())) / \(Int(goal)) g")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: min(value, goal), total: max(goal, 1))
                .tint(color)
        }
    }
}

// MARK: - Training card

struct TrainingCard: View {
    /// The selected day's sets.
    let sets: [LiftSet]
    /// Routines attached to the selected day (may have no sets yet).
    let sessions: [WorkoutSession]
    let unit: WeightUnit
    let onOpen: () -> Void


    private struct MovementSummary: Identifiable {
        let movement: Movement
        let sets: [LiftSet]
        var id: PersistentIdentifier { movement.persistentModelID }
        var topSet: LiftSet? { sets.max { $0.weightKg < $1.weightKg } }
    }

    private var byMovement: [MovementSummary] {
        Dictionary(grouping: sets) { $0.movement }
            .compactMap { movement, sets in movement.map { MovementSummary(movement: $0, sets: sets) } }
            .sorted { ($0.sets.map(\.date).min() ?? .now) < ($1.sets.map(\.date).min() ?? .now) }
    }

    private var routineNames: String {
        let names = sessions.compactMap { $0.routine?.name } + byMovement.compactMap { $0.movement.routine?.name }
        return Set(names).sorted().joined(separator: " + ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Training", systemImage: "dumbbell",
                       actionTitle: sets.isEmpty && sessions.isEmpty ? "Start" : "Open", action: onOpen)

            if sets.isEmpty {
                if !routineNames.isEmpty {
                    Text(routineNames).font(.title3.bold())
                }
                Text(sessions.isEmpty ? "No workout logged." : "No sets logged yet.")
                    .foregroundStyle(.secondary)
            } else {
                if !routineNames.isEmpty {
                    Text(routineNames).font(.title3.bold())
                }

                HStack(spacing: 0) {
                    StatTile(value: "\(byMovement.count)", label: "Movements")
                    StatTile(value: "\(sets.count)", label: "Sets")
                }

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(byMovement) { summary in
                        HStack {
                            Text(summary.movement.name)
                            Spacer()
                            if let top = summary.topSet {
                                Text("\(summary.sets.count) sets · top \(unit.fromKg(top.weightKg), format: .number.precision(.fractionLength(0...1)))×\(top.reps)")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
        .card()
    }
}

struct StatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Body weight card
struct BodyWeightCard: View {
    /// Newest first.
    let entries: [WeightEntry]
    let unit: WeightUnit
    let day: Date
    let onLog: () -> Void
    
    private var loggedToday: Bool {
        entries.contains { Calendar.current.isDate($0.date, inSameDayAs: day) }
    }

    private var latest: WeightEntry? { entries.first }

    /// Change vs. the most recent entry at least 7 days older than the latest one.
    private var weeklyChangeKg: Double? {
        guard let latest,
              let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: latest.date),
              let older = entries.first(where: { $0.date <= cutoff })
        else { return nil }
        return latest.weightKg - older.weightKg
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Body weight", systemImage: "scalemass", actionTitle: "Log", action: onLog)

            if let latest {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(unit.fromKg(latest.weightKg), format: .number.precision(.fractionLength(1)))
                        .font(.title.bold())
                        .monospacedDigit()
                    Text(unit.rawValue).foregroundStyle(.secondary)
                    Spacer()
                    if let change = weeklyChangeKg {
                        // Neutral color on purpose: gaining is good on a bulk, bad on a cut.
                        Label("\(unit.fromKg(change), format: .number.precision(.fractionLength(1)).sign(strategy: .always())) \(unit.rawValue)/wk",
                              systemImage: change < 0 ? "arrow.down.right" : "arrow.up.right")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .opacity(loggedToday ? 1 : 0.3)

                NavigationLink {
                    WeightHistoryScreen()
                } label: {
                    HStack {
                        Text("Last logged \(latest.date, format: .relative(presentation: .named)) · History")
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            } else {
                Text("No weigh-ins yet.")
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

#Preview {
    HomeScreen(selectedTab: .constant(.home),
               selectedDate: .constant(Date.now.startOfDay),
               showCalendar: .constant(false))
        .modelContainer(for: AppSchema.models, inMemory: true)
}
