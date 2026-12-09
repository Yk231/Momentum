import Foundation
import SwiftData

/// Runs the coach's tools against on-device SwiftData. Read tools return compact JSON
/// aggregates computed by `CoachMath`; write tools return a `CoachProposal` the user must confirm.
struct CoachToolbox {
    let context: ModelContext
    let unit: WeightUnit
    let sex: BiologicalSex
    var now: Date = .now
    var calendar: Calendar = .current

    struct Outcome {
        var content: String
        var isError = false
        var proposal: CoachProposal?
        /// Short line shown in the chat, e.g. "Checked your weight trend".
        var activity: String
    }

    func run(name: String, input: JSONValue) -> Outcome {
        do {
            switch name {
            case "get_weight_trend":
                return Outcome(content: try weightTrend(days: days(input)), activity: "Checked your weight trend")
            case "get_nutrition_summary":
                return Outcome(content: try nutritionSummary(days: days(input)), activity: "Checked your nutrition")
            case "get_workout_history":
                return Outcome(content: try workoutHistory(days: days(input), exercise: input["exercise"]?.stringValue),
                               activity: "Checked your training")
            case "get_goals":
                return Outcome(content: try goals(), activity: "Checked your goals")
            case "get_current_plan":
                return Outcome(content: try currentPlan(), activity: "Checked your routines")
            case "log_food":
                let proposal = try foodProposal(try input.decode(LogFoodInput.self))
                return Outcome(content: try encode(PendingResult(status: "shown_to_user_for_confirmation",
                                                                 totalCalories: r0(proposal.total.calories))),
                               proposal: .food(proposal), activity: "Prepared a food log")
            case "propose_workout_plan":
                let proposal = try workoutProposal(try input.decode(WorkoutPlanInput.self))
                return Outcome(content: try encode(PendingResult(status: "shown_to_user_for_confirmation", totalCalories: nil)),
                               proposal: .workoutPlan(proposal), activity: "Drafted a workout plan")
            case "propose_diet_targets":
                let proposal = try dietProposal(try input.decode(DietTargetsInput.self))
                return Outcome(content: try encode(DietProposalResult(proposal: proposal)),
                               proposal: .dietTargets(proposal), activity: "Drafted diet targets")
            default:
                return Outcome(content: "Unknown tool \(name).", isError: true, activity: "Unknown tool")
            }
        } catch let error as ToolInputError {
            return Outcome(content: error.message, isError: true, activity: "Couldn't use \(name)")
        } catch {
            return Outcome(content: "Invalid input for \(name): \(error)", isError: true, activity: "Couldn't use \(name)")
        }
    }

    // MARK: - Read tools

    private func weightTrend(days: Int) throws -> String {
        let since = windowStart(days)
        let weighIns = try fetchWeighIns(since: since)
        guard let trend = CoachMath.weightTrend(weighIns) else {
            return try encode(NoData(message: "No weigh-ins in the last \(days) days."))
        }
        return try encode(WeightTrendResult(
            days: days, unit: unit.rawValue,
            weighIns: trend.weighInCount,
            first: r1(unit.fromKg(trend.firstKg)),
            latest: r1(unit.fromKg(trend.latestKg)),
            change: r1(unit.fromKg(trend.changeKg)),
            recent7DayAverage: r1(unit.fromKg(trend.recentAverageKg)),
            ratePerWeek: trend.ratePerWeekKg.map { r2(unit.fromKg($0)) },
            ratePercentBodyweightPerWeek: trend.ratePercentBodyweightPerWeek.map(r2)))
    }

    private func nutritionSummary(days: Int) throws -> String {
        let since = windowStart(days)
        let foods = try context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= since }))
        let intakes = CoachMath.dailyIntakes(foods.map { ($0.date, $0.totals) }, calendar: calendar)
        let targets = MacroTargets(goal: try latestGoal())

        guard let summary = CoachMath.nutritionSummary(intakes, targets: targets, calendar: calendar) else {
            return try encode(NoData(message: "No food logged in the last \(days) days."))
        }
        let maintenance = CoachMath.estimatedMaintenanceCalories(intakes: intakes, weighIns: try fetchWeighIns(since: since))

        return try encode(NutritionResult(
            days: days, daysLogged: summary.daysLogged,
            averageCalories: r0(summary.average.calories),
            averageProteinG: r0(summary.average.protein),
            averageCarbsG: r0(summary.average.carbs),
            averageFatG: r0(summary.average.fat),
            averageFiberG: r0(summary.average.fiber),
            averageSodiumMg: r0(summary.average.sodiumMg),
            targetCalories: r0(targets.calories),
            targetProteinG: r0(targets.protein),
            daysWithin10PctOfCalorieTarget: summary.daysOnCalorieTarget,
            daysProteinAtLeast95PctOfTarget: summary.daysHitProtein,
            weekdayAverageCalories: summary.weekdayAverageCalories.map(r0),
            weekendAverageCalories: summary.weekendAverageCalories.map(r0),
            estimatedMaintenanceCalories: maintenance.map(r0),
            note: "Averages cover logged days only."))
    }

    private func workoutHistory(days: Int, exercise: String?) throws -> String {
        let since = windowStart(days)
        var sets = try context.fetch(FetchDescriptor<LiftSet>(sortBy: [SortDescriptor(\.date)]))
            .compactMap { set -> CoachMath.LoggedSet? in
                guard let movement = set.movement else { return nil }
                return .init(movement: movement.name, routine: movement.routine?.name,
                             date: set.date, reps: set.reps, kg: set.weightKg)
            }
        if let exercise, !exercise.isEmpty {
            sets = sets.filter { $0.movement.localizedCaseInsensitiveContains(exercise) }
        }

        let summary = CoachMath.trainingSummary(allSets: sets, windowStart: since, calendar: calendar)
        guard !summary.movements.isEmpty else {
            return try encode(NoData(message: "No sets logged in the last \(days) days\(exercise.map { " for \($0)" } ?? "")."))
        }

        func best(_ b: CoachMath.BestSet) -> BestSetResult {
            BestSetResult(date: dateString(b.date), weight: r1(unit.fromKg(b.kg)), reps: b.reps)
        }
        return try encode(WorkoutResult(
            days: days, unit: unit.rawValue, trainingDays: summary.trainingDays,
            movements: summary.movements.prefix(20).map {
                MovementResult(name: $0.name, routine: $0.routine, sessions: $0.sessions, sets: $0.sets,
                               firstSessionBestSet: best($0.firstSessionBest),
                               latestSessionBestSet: best($0.latestSessionBest),
                               bestSetInPeriod: best($0.bestInWindow),
                               personalRecordsInPeriod: $0.personalRecords,
                               lastTrained: dateString($0.lastTrained))
            }))
    }

    private func goals() throws -> String {
        let goal = try latestGoal()
        let targets = MacroTargets(goal: goal)
        let latestWeight = try fetchWeighIns(since: nil).last
        return try encode(GoalsResult(
            isSet: goal != nil, unit: unit.rawValue,
            calories: r0(targets.calories), proteinG: r0(targets.protein),
            carbsG: r0(targets.carbs), fatG: r0(targets.fat),
            targetWeight: goal?.targetWeightKg.map { r1(unit.fromKg($0)) },
            currentWeight: latestWeight.map { r1(unit.fromKg($0.kg)) },
            sex: sex.rawValue,
            calorieFloor: r0(CoachSafety.calorieFloor(for: sex))))
    }

    private func currentPlan() throws -> String {
        let routines = try context.fetch(FetchDescriptor<Routine>(sortBy: [SortDescriptor(\.order)]))
        return try encode(PlanResult(routines: routines.map { routine in
            RoutineResult(name: routine.name,
                          lastTrained: routine.lastTrained.map(dateString),
                          movements: routine.orderedMovements.map {
                              "\($0.name) — \($0.targetSets) × \($0.targetReps)"
                          })
        }))
    }

    // MARK: - Write tools (proposals)

    private func foodProposal(_ input: LogFoodInput) throws -> FoodLogProposal {
        let today = calendar.startOfDay(for: now)
        var day = today
        if let dateText = input.date {
            guard let parsed = Self.dateFormatter.date(from: dateText) else {
                throw ToolInputError("date must be YYYY-MM-DD.")
            }
            guard parsed <= today else { throw ToolInputError("Can't log food on a future date.") }
            day = parsed
        }
        guard (1...20).contains(input.items.count) else { throw ToolInputError("Provide 1–20 items.") }

        let items = try input.items.map { item -> FoodLogProposal.Item in
            guard let meal = MealType(rawValue: item.meal.lowercased()) else {
                throw ToolInputError("meal must be breakfast, lunch, dinner or snacks.")
            }
            let facts = NutritionFacts(calories: item.calories, protein: item.proteinG, carbs: item.carbsG,
                                       fat: item.fatG, fiber: item.fiberG ?? 0, sugar: item.sugarG ?? 0,
                                       saturatedFat: item.saturatedFatG ?? 0, sodiumMg: item.sodiumMg ?? 0,
                                       cholesterolMg: item.cholesterolMg ?? 0, potassiumMg: item.potassiumMg ?? 0)
            let values = [facts.calories, facts.protein, facts.carbs, facts.fat, facts.fiber, facts.sugar,
                          facts.saturatedFat, facts.sodiumMg, facts.cholesterolMg, facts.potassiumMg]
            guard values.allSatisfy({ $0 >= 0 && $0.isFinite }), facts.calories <= 3000 else {
                throw ToolInputError("Nutrition values must be non-negative, with ≤ 3000 kcal per serving.")
            }
            guard (0.1...20).contains(item.servings) else { throw ToolInputError("servings must be 0.1–20.") }
            return .init(name: item.name, meal: meal, servings: item.servings,
                         servingDescription: item.servingDescription, perServing: facts)
        }
        return FoodLogProposal(day: day, items: items)
    }

    private func workoutProposal(_ input: WorkoutPlanInput) throws -> WorkoutPlanProposal {
        guard (1...7).contains(input.days.count) else { throw ToolInputError("A plan needs 1–7 days.") }
        let days = try input.days.map { day -> WorkoutPlanProposal.Day in
            guard (1...12).contains(day.movements.count) else {
                throw ToolInputError("Each day needs 1–12 movements.")
            }
            let movements = try day.movements.map { movement -> WorkoutPlanProposal.PlannedMovement in
                guard (1...10).contains(movement.sets) else { throw ToolInputError("sets must be 1–10.") }
                return .init(name: movement.name, sets: movement.sets, reps: movement.reps, notes: movement.notes)
            }
            return .init(name: day.name, movements: movements)
        }
        return WorkoutPlanProposal(name: input.name, notes: input.notes, days: days)
    }

    private func dietProposal(_ input: DietTargetsInput) throws -> DietTargetsProposal {
        // Prefer the maintenance estimate from the user's own data; fall back to the model's guess.
        let since = windowStart(28)
        let foods = try context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= since }))
        let intakes = CoachMath.dailyIntakes(foods.map { ($0.date, $0.totals) }, calendar: calendar)
        let weighIns = try fetchWeighIns(since: since)
        let maintenance = CoachMath.estimatedMaintenanceCalories(intakes: intakes, weighIns: weighIns)
            ?? input.estimatedMaintenanceCalories
        let bodyweight = try fetchWeighIns(since: nil).last?.kg

        let adjusted = CoachSafety.adjust(
            .init(calories: input.calories, protein: input.proteinG, carbs: input.carbsG, fat: input.fatG),
            sex: sex, bodyweightKg: bodyweight, maintenanceCalories: maintenance)

        return DietTargetsProposal(calories: Int(adjusted.calories), protein: Int(adjusted.protein),
                                   carbs: Int(adjusted.carbs), fat: Int(adjusted.fat),
                                   targetWeightKg: input.targetWeight.map(unit.toKg),
                                   rationale: input.rationale, safetyNotes: adjusted.notes)
    }

    // MARK: - Fetch helpers

    private func fetchWeighIns(since: Date?) throws -> [CoachMath.WeighIn] {
        var descriptor = FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date)])
        if let since { descriptor.predicate = #Predicate { $0.date >= since } }
        return try context.fetch(descriptor).map { .init(date: $0.date, kg: $0.weightKg) }
    }

    private func latestGoal() throws -> Goal? {
        var descriptor = FetchDescriptor<Goal>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func days(_ input: JSONValue) -> Int {
        min(max(input["days"]?.intValue ?? 30, 1), 365)
    }

    /// Start of the day `days - 1` days ago, so "7 days" means today plus the 6 before it.
    private func windowStart(_ days: Int) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
    }

    // MARK: - Encoding

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private func dateString(_ date: Date) -> String { Self.dateFormatter.string(from: date) }

    private func encode<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    private func r0(_ value: Double) -> Double { value.rounded() }
    private func r1(_ value: Double) -> Double { (value * 10).rounded() / 10 }
    private func r2(_ value: Double) -> Double { (value * 100).rounded() / 100 }
}

struct ToolInputError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

// MARK: - Tool inputs (decoded from the model's JSON with convertFromSnakeCase)

private struct LogFoodInput: Decodable {
    struct Item: Decodable {
        let name: String
        let meal: String
        let servings: Double
        let servingDescription: String
        let calories: Double
        let proteinG: Double
        let carbsG: Double
        let fatG: Double
        let fiberG: Double?
        let sugarG: Double?
        let saturatedFatG: Double?
        let sodiumMg: Double?
        let cholesterolMg: Double?
        let potassiumMg: Double?
    }
    let date: String?
    let items: [Item]
}

private struct WorkoutPlanInput: Decodable {
    struct Day: Decodable {
        let name: String
        let movements: [Movement]
    }
    struct Movement: Decodable {
        let name: String
        let sets: Int
        let reps: String
        let notes: String?
    }
    let name: String
    let notes: String?
    let days: [Day]
}

private struct DietTargetsInput: Decodable {
    let calories: Double
    let proteinG: Double
    let carbsG: Double
    let fatG: Double
    let targetWeight: Double?
    let estimatedMaintenanceCalories: Double?
    let rationale: String?
}

// MARK: - Tool results (encoded with convertToSnakeCase)

private struct NoData: Encodable { let message: String }

private struct PendingResult: Encodable {
    let status: String
    let totalCalories: Double?
}

private struct WeightTrendResult: Encodable {
    let days: Int
    let unit: String
    let weighIns: Int
    let first: Double
    let latest: Double
    let change: Double
    let recent7DayAverage: Double
    let ratePerWeek: Double?
    let ratePercentBodyweightPerWeek: Double?
}

private struct NutritionResult: Encodable {
    let days: Int
    let daysLogged: Int
    let averageCalories: Double
    let averageProteinG: Double
    let averageCarbsG: Double
    let averageFatG: Double
    let averageFiberG: Double
    let averageSodiumMg: Double
    let targetCalories: Double
    let targetProteinG: Double
    let daysWithin10PctOfCalorieTarget: Int
    let daysProteinAtLeast95PctOfTarget: Int
    let weekdayAverageCalories: Double?
    let weekendAverageCalories: Double?
    let estimatedMaintenanceCalories: Double?
    let note: String
}

private struct BestSetResult: Encodable {
    let date: String
    let weight: Double
    let reps: Int
}

private struct MovementResult: Encodable {
    let name: String
    let routine: String?
    let sessions: Int
    let sets: Int
    let firstSessionBestSet: BestSetResult
    let latestSessionBestSet: BestSetResult
    let bestSetInPeriod: BestSetResult
    let personalRecordsInPeriod: Int
    let lastTrained: String
}

private struct WorkoutResult: Encodable {
    let days: Int
    let unit: String
    let trainingDays: Int
    let movements: [MovementResult]
}

private struct GoalsResult: Encodable {
    let isSet: Bool
    let unit: String
    let calories: Double
    let proteinG: Double
    let carbsG: Double
    let fatG: Double
    let targetWeight: Double?
    let currentWeight: Double?
    let sex: String
    let calorieFloor: Double
}

private struct RoutineResult: Encodable {
    let name: String
    let lastTrained: String?
    let movements: [String]
}

private struct PlanResult: Encodable { let routines: [RoutineResult] }

private struct DietProposalResult: Encodable {
    let status = "shown_to_user_for_confirmation"
    let calories: Int
    let proteinG: Int
    let carbsG: Int
    let fatG: Int
    let safetyAdjustments: [String]

    init(proposal: DietTargetsProposal) {
        calories = proposal.calories
        proteinG = proposal.protein
        carbsG = proposal.carbs
        fatG = proposal.fat
        safetyAdjustments = proposal.safetyNotes
    }
}
