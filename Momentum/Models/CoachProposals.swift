import Foundation
import SwiftData

/// Things the coach wants to change. Nothing is written to SwiftData until the user taps Save.
enum CoachProposal: Identifiable {
    case food(FoodLogProposal)
    case workoutPlan(WorkoutPlanProposal)
    case dietTargets(DietTargetsProposal)

    var id: UUID {
        switch self {
        case .food(let p): p.id
        case .workoutPlan(let p): p.id
        case .dietTargets(let p): p.id
        }
    }

    /// Saves the proposal and returns a note for the model, so it knows what actually happened.
    func save(in context: ModelContext) -> String {
        switch self {
        case .food(let p): p.save(in: context)
        case .workoutPlan(let p): p.save(in: context)
        case .dietTargets(let p): p.save(in: context)
        }
    }

    var dismissedNote: String {
        switch self {
        case .food: "The user dismissed the food log card; nothing was saved."
        case .workoutPlan(let p): "The user dismissed the workout plan \"\(p.name)\"; nothing was saved."
        case .dietTargets: "The user dismissed the proposed diet targets; goals are unchanged."
        }
    }
}

enum ProposalStatus { case pending, saved, dismissed }

// MARK: - Food

struct FoodLogProposal: Identifiable {
    struct Item: Identifiable {
        let id = UUID()
        let name: String
        let meal: MealType
        let servings: Double
        let servingDescription: String
        let perServing: NutritionFacts
        var total: NutritionFacts { perServing * servings }
    }

    let id = UUID()
    let day: Date
    let items: [Item]
    var total: NutritionFacts { items.reduce(.zero) { $0 + $1.total } }

    func save(in context: ModelContext) -> String {
        let date = FoodEntry.logDate(for: day)
        for item in items {
            context.insert(FoodEntry(date: date, name: item.name, mealType: item.meal,
                                     servings: item.servings, servingDescription: item.servingDescription,
                                     perServing: item.perServing))
        }
        return "The user saved \(items.count) food item(s) to their diary (\(Int(total.calories.rounded())) kcal)."
    }
}

// MARK: - Workout plan

struct WorkoutPlanProposal: Identifiable {
    struct Day: Identifiable {
        let id = UUID()
        let name: String
        let movements: [PlannedMovement]
    }

    struct PlannedMovement: Identifiable {
        let id = UUID()
        let name: String
        let sets: Int
        let reps: String
        let notes: String?
    }

    let id = UUID()
    let name: String
    let notes: String?
    let days: [Day]

    /// Adds each day as a new routine folder after the existing ones. Existing routines are never
    /// replaced, because their movements hold the user's logged history.
    func save(in context: ModelContext) -> String {
        let existing = (try? context.fetch(FetchDescriptor<Routine>())) ?? []
        var nextOrder = (existing.map(\.order).max() ?? -1) + 1

        for day in days {
            let routine = Routine(name: day.name, symbol: "figure.strengthtraining.traditional", order: nextOrder)
            nextOrder += 1
            context.insert(routine)
            for (index, planned) in day.movements.enumerated() {
                let movement = Movement(name: planned.name, order: index, targetSets: planned.sets,
                                        targetReps: planned.reps, notes: planned.notes)
                context.insert(movement)
                movement.routine = routine
            }
        }
        return "The user saved the plan \"\(name)\": \(days.count) new routine folder(s) in the Workouts tab."
    }
}

// MARK: - Diet targets

struct DietTargetsProposal: Identifiable {
    let id = UUID()
    let calories: Int
    let protein: Int
    let carbs: Int
    let fat: Int
    let targetWeightKg: Double?
    let rationale: String?
    /// Explanations of any changes CoachSafety made to what the model asked for.
    let safetyNotes: [String]

    func save(in context: ModelContext) -> String {
        var descriptor = FetchDescriptor<Goal>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = 1

        if let goal = try? context.fetch(descriptor).first {
            goal.dailyCalories = calories
            goal.proteinGrams = protein
            goal.carbsGrams = carbs
            goal.fatGrams = fat
            if let targetWeightKg { goal.targetWeightKg = targetWeightKg }
            goal.updatedAt = .now
        } else {
            context.insert(Goal(targetWeightKg: targetWeightKg, dailyCalories: calories,
                                proteinGrams: protein, carbsGrams: carbs, fatGrams: fat))
        }
        return "The user saved new daily targets: \(calories) kcal, \(protein) g protein, \(carbs) g carbs, \(fat) g fat."
    }
}
