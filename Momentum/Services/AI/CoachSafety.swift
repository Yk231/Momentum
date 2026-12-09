import Foundation

enum BiologicalSex: String, CaseIterable, Identifiable {
    case male, female, unspecified
    var id: String { rawValue }
    var title: String { self == .unspecified ? "Not set" : rawValue.capitalized }
}

/// Hard limits on anything the coach proposes. Enforced here in Swift, not only in the prompt,
/// so no phrasing of a request can talk the model past them.
enum CoachSafety {
    /// Max planned loss: ~1% of body weight per week.
    static let maxLossFractionPerWeek = 0.01

    /// 1,200 kcal for women, 1,500 otherwise. "Not set" uses the stricter floor.
    static func calorieFloor(for sex: BiologicalSex) -> Double {
        sex == .female ? 1200 : 1500
    }

    /// Largest daily deficit that keeps loss at or under 1% of body weight per week.
    static func maxDailyDeficit(bodyweightKg: Double) -> Double {
        bodyweightKg * maxLossFractionPerWeek * CoachMath.kcalPerKg / 7
    }

    struct DietTargets: Equatable {
        var calories: Double
        var protein: Double
        var carbs: Double
        var fat: Double
        var notes: [String] = []
    }

    static func adjust(_ proposed: DietTargets, sex: BiologicalSex,
                       bodyweightKg: Double?, maintenanceCalories: Double?) -> DietTargets {
        var result = proposed
        result.protein = max(0, result.protein)
        result.carbs = max(0, result.carbs)
        result.fat = max(0, result.fat)

        // 1. Rate-of-loss limit, when we know body weight and maintenance.
        if let bodyweightKg, let maintenanceCalories {
            let minimumForRate = maintenanceCalories - maxDailyDeficit(bodyweightKg: bodyweightKg)
            if result.calories < minimumForRate {
                result.calories = minimumForRate
                result.notes.append("Raised calories so planned loss stays under 1% of body weight per week.")
            }
        }

        // 2. Absolute floor.
        let floor = calorieFloor(for: sex)
        if result.calories < floor {
            result.calories = floor
            result.notes.append("Raised calories to the \(Int(floor)) kcal minimum.")
        }

        // 3. Make macros add up to calories: keep protein and fat, fill the rest with carbs.
        let macroCalories = result.protein * 4 + result.carbs * 4 + result.fat * 9
        if abs(macroCalories - result.calories) > result.calories * 0.05 {
            let carbs = (result.calories - result.protein * 4 - result.fat * 9) / 4
            if carbs >= 0 {
                result.carbs = carbs
            } else {
                result.carbs = 0
                result.fat = max(0, (result.calories - result.protein * 4) / 9)
            }
            result.notes.append("Adjusted macros so they add up to the calorie target.")
        }

        result.calories = result.calories.rounded()
        result.protein = result.protein.rounded()
        result.carbs = result.carbs.rounded()
        result.fat = result.fat.rounded()
        return result
    }
}
