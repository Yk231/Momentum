import Foundation

enum CoachMath {
    /// Rough energy content of 1 kg of body-weight change.
    static let kcalPerKg = 7700.0

    struct WeighIn: Equatable {
        let date: Date
        let kg: Double
    }

    struct DayIntake: Equatable {
        let day: Date
        let facts: NutritionFacts
    }

    struct LoggedSet: Equatable {
        let movement: String
        let routine: String?
        let date: Date
        let reps: Int
        let kg: Double
    }

    // MARK: - Weight
    struct WeightTrend: Equatable {
        let weighInCount: Int
        let firstKg: Double
        let latestKg: Double
        let changeKg: Double
        /// Average of the last 7 days of weigh-ins in the window (smooths water swings).
        let recentAverageKg: Double
        /// From a least-squares line through every weigh-in, so one odd day doesn't skew it.
        let ratePerWeekKg: Double?
        let ratePercentBodyweightPerWeek: Double?
    }

    /// Least-squares slope in kg per day. Nil with fewer than 2 weigh-ins or all at one instant.
    static func slopeKgPerDay(_ weighIns: [WeighIn]) -> Double? {
        guard weighIns.count >= 2, let origin = weighIns.map(\.date).min() else { return nil }
        let xs = weighIns.map { $0.date.timeIntervalSince(origin) / 86_400 }
        let ys = weighIns.map(\.kg)
        let meanX = xs.reduce(0, +) / Double(xs.count)
        let meanY = ys.reduce(0, +) / Double(ys.count)
        let sxx = xs.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        guard sxx > 0 else { return nil }
        let sxy = zip(xs, ys).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) }
        return sxy / sxx
    }

    static func weightTrend(_ weighIns: [WeighIn]) -> WeightTrend? {
        let sorted = weighIns.sorted { $0.date < $1.date }
        guard let first = sorted.first, let last = sorted.last else { return nil }

        let recentCutoff = last.date.addingTimeInterval(-7 * 86_400)
        let recent = sorted.filter { $0.date > recentCutoff }
        let recentAverage = recent.map(\.kg).reduce(0, +) / Double(recent.count)

        let rate = slopeKgPerDay(sorted).map { $0 * 7 }
        return WeightTrend(weighInCount: sorted.count,
                           firstKg: first.kg,
                           latestKg: last.kg,
                           changeKg: last.kg - first.kg,
                           recentAverageKg: recentAverage,
                           ratePerWeekKg: rate,
                           ratePercentBodyweightPerWeek: rate.map { $0 / last.kg * 100 })
    }

    // MARK: - Nutrition
    /// Sums food entries into one intake per calendar day, oldest first.
    static func dailyIntakes(_ entries: [(date: Date, facts: NutritionFacts)],
                             calendar: Calendar = .current) -> [DayIntake] {
        Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
            .map { day, items in DayIntake(day: day, facts: items.reduce(.zero) { $0 + $1.facts }) }
            .sorted { $0.day < $1.day }
    }

    struct NutritionSummary: Equatable {
        let daysLogged: Int
        let average: NutritionFacts
        /// Days within ±10% of the calorie target.
        let daysOnCalorieTarget: Int
        /// Days reaching at least 95% of the protein target.
        let daysHitProtein: Int
        let weekdayAverageCalories: Double?
        let weekendAverageCalories: Double?
    }

    static func nutritionSummary(_ days: [DayIntake], targets: MacroTargets,
                                 calendar: Calendar = .current) -> NutritionSummary? {
        guard !days.isEmpty else { return nil }
        let count = Double(days.count)
        let average = days.reduce(NutritionFacts.zero) { $0 + $1.facts } * (1 / count)

        let onCalories = days.filter { abs($0.facts.calories - targets.calories) <= targets.calories * 0.10 }.count
        let hitProtein = days.filter { $0.facts.protein >= targets.protein * 0.95 }.count

        let weekend = days.filter { calendar.isDateInWeekend($0.day) }.map(\.facts.calories)
        let weekday = days.filter { !calendar.isDateInWeekend($0.day) }.map(\.facts.calories)

        return NutritionSummary(daysLogged: days.count,
                                average: average,
                                daysOnCalorieTarget: onCalories,
                                daysHitProtein: hitProtein,
                                weekdayAverageCalories: mean(weekday),
                                weekendAverageCalories: mean(weekend))
    }

    /// Adaptive maintenance estimate: what you ate, minus the energy that went into (or came out
    /// of) body weight. Needs ≥ 14 days between weigh-ins, ≥ 3 weigh-ins and ≥ 10 logged days,
    /// otherwise water-weight noise dominates and it returns nil.
    static func estimatedMaintenanceCalories(intakes: [DayIntake], weighIns: [WeighIn]) -> Double? {
        guard intakes.count >= 10, weighIns.count >= 3,
              let first = weighIns.map(\.date).min(), let last = weighIns.map(\.date).max(),
              last.timeIntervalSince(first) >= 14 * 86_400,
              let slope = slopeKgPerDay(weighIns),
              let averageIntake = mean(intakes.map(\.facts.calories))
        else { return nil }
        return averageIntake - slope * kcalPerKg
    }

    // MARK: - Training

    struct BestSet: Equatable {
        let date: Date
        let kg: Double
        let reps: Int
    }

    struct MovementProgress: Equatable {
        let name: String
        let routine: String?
        let sessions: Int
        let sets: Int
        let firstSessionBest: BestSet
        let latestSessionBest: BestSet
        let bestInWindow: BestSet
        let personalRecords: Int
        let lastTrained: Date
    }

    struct TrainingSummary: Equatable {
        let trainingDays: Int
        let movements: [MovementProgress]
    }

    /// Heaviest set, ties broken by more reps.
    static func bestSet(_ sets: [LoggedSet]) -> BestSet? {
        sets.max { ($0.kg, $0.reps) < ($1.kg, $1.reps) }
            .map { BestSet(date: $0.date, kg: $0.kg, reps: $0.reps) }
    }

    /// `allSets` is the full history so PRs are judged against everything before the window;
    /// only sets on or after `windowStart` are summarized.
    static func trainingSummary(allSets: [LoggedSet], windowStart: Date,
                                calendar: Calendar = .current) -> TrainingSummary {
        let inWindow = allSets.filter { $0.date >= windowStart }
        let trainingDays = Set(inWindow.map { calendar.startOfDay(for: $0.date) }).count

        let movements = Dictionary(grouping: allSets, by: \.movement).compactMap { name, history -> MovementProgress? in
            let samples = history.map { LiftMath.SetSample(date: $0.date, reps: $0.reps, weightKg: $0.kg) }
            let prIndices = LiftMath.personalRecordIndices(in: samples)
            let windowIndices = history.indices.filter { history[$0].date >= windowStart }
            guard !windowIndices.isEmpty else { return nil }

            let windowSets = windowIndices.map { history[$0] }
            let sessions = Dictionary(grouping: windowSets) { calendar.startOfDay(for: $0.date) }
            guard let firstDay = sessions.keys.min(), let lastDay = sessions.keys.max(),
                  let first = bestSet(sessions[firstDay] ?? []),
                  let latest = bestSet(sessions[lastDay] ?? []),
                  let best = bestSet(windowSets),
                  let lastTrained = windowSets.map(\.date).max()
            else { return nil }

            return MovementProgress(name: name,
                                    routine: history.first?.routine,
                                    sessions: sessions.count,
                                    sets: windowSets.count,
                                    firstSessionBest: first,
                                    latestSessionBest: latest,
                                    bestInWindow: best,
                                    personalRecords: windowIndices.filter { prIndices.contains($0) }.count,
                                    lastTrained: lastTrained)
        }
        .sorted { $0.lastTrained > $1.lastTrained }

        return TrainingSummary(trainingDays: trainingDays, movements: movements)
    }

    // MARK: - Helpers

    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}
