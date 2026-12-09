import Foundation

/// Value type for nutrition math (per serving, per meal, per day).
struct NutritionFacts: Hashable {
    var calories = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0
    var fiber = 0.0
    var sugar = 0.0
    var saturatedFat = 0.0
    var sodiumMg = 0.0
    var cholesterolMg = 0.0
    var potassiumMg = 0.0

    static let zero = NutritionFacts()

    static func + (lhs: NutritionFacts, rhs: NutritionFacts) -> NutritionFacts {
        NutritionFacts(calories: lhs.calories + rhs.calories,
                       protein: lhs.protein + rhs.protein,
                       carbs: lhs.carbs + rhs.carbs,
                       fat: lhs.fat + rhs.fat,
                       fiber: lhs.fiber + rhs.fiber,
                       sugar: lhs.sugar + rhs.sugar,
                       saturatedFat: lhs.saturatedFat + rhs.saturatedFat,
                       sodiumMg: lhs.sodiumMg + rhs.sodiumMg,
                       cholesterolMg: lhs.cholesterolMg + rhs.cholesterolMg,
                       potassiumMg: lhs.potassiumMg + rhs.potassiumMg)
    }

    static func * (lhs: NutritionFacts, factor: Double) -> NutritionFacts {
        NutritionFacts(calories: lhs.calories * factor,
                       protein: lhs.protein * factor,
                       carbs: lhs.carbs * factor,
                       fat: lhs.fat * factor,
                       fiber: lhs.fiber * factor,
                       sugar: lhs.sugar * factor,
                       saturatedFat: lhs.saturatedFat * factor,
                       sodiumMg: lhs.sodiumMg * factor,
                       cholesterolMg: lhs.cholesterolMg * factor,
                       potassiumMg: lhs.potassiumMg * factor)
    }

    /// Rows for the Diet tab's nutrient summary. Micronutrient targets are FDA Daily Values.
    func lines(targets: MacroTargets) -> [NutrientLine] {
        [
            NutrientLine(name: "Protein", value: protein, target: targets.protein, unit: "g"),
            NutrientLine(name: "Carbs", value: carbs, target: targets.carbs, unit: "g"),
            NutrientLine(name: "Fat", value: fat, target: targets.fat, unit: "g"),
            NutrientLine(name: "Fiber", value: fiber, target: 28, unit: "g"),
            NutrientLine(name: "Sugar", value: sugar, target: nil, unit: "g"),
            NutrientLine(name: "Saturated fat", value: saturatedFat, target: 20, unit: "g"),
            NutrientLine(name: "Sodium", value: sodiumMg, target: 2300, unit: "mg"),
            NutrientLine(name: "Cholesterol", value: cholesterolMg, target: 300, unit: "mg"),
            NutrientLine(name: "Potassium", value: potassiumMg, target: 4700, unit: "mg"),
        ]
    }
}

struct NutrientLine: Identifiable {
    let name: String
    let value: Double
    let target: Double?
    let unit: String
    var id: String { name }
}

extension Sequence where Element == FoodEntry {
    var totals: NutritionFacts { reduce(.zero) { $0 + $1.totals } }
}

struct MacroTargets {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double

    /// Used until the user sets goals in the Diet tab.
    static let placeholder = MacroTargets(calories: 2500, protein: 180, carbs: 280, fat: 75)

    init(calories: Double, protein: Double, carbs: Double, fat: Double) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    init(goal: Goal?) {
        guard let goal else { self = .placeholder; return }
        self.init(calories: Double(goal.dailyCalories),
                  protein: Double(goal.proteinGrams),
                  carbs: Double(goal.carbsGrams),
                  fat: Double(goal.fatGrams))
    }
}
