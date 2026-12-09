import Foundation

/// A food from a database (USDA, Open Food Facts) or the user's own history, before it's logged.
/// Nutrition is precomputed for each serving option, so the UI only multiplies by "number of servings".
struct FoodProduct: Identifiable, Hashable {
    enum Source: String, Hashable {
        case usda, openFoodFacts, history

        var label: String {
            switch self {
            case .usda: "USDA FoodData Central"
            case .openFoodFacts: "Open Food Facts"
            case .history: "Your foods"
            }
        }
    }

    let id: String
    var name: String
    var brand: String?
    var barcode: String?
    var source: Source
    /// The first option is the default (the label serving when the food has one).
    var servingOptions: [ServingOption]
    /// Prefilled "number of servings". Recent foods reuse the amount logged last time.
    var suggestedServings: Double = 1
    /// USDA id, used to fetch household portions for generic foods.
    var fdcId: Int?
    /// Lab-analyzed or survey food (USDA Foundation / SR Legacy / FNDDS) rather than a brand's label.
    var isGeneric = false
    /// Nutrition per 100 g (or 100 ml), when known. Lets portions be added later.
    var per100: NutritionFacts?

    var defaultServing: ServingOption? { servingOptions.first }

    /// Puts household portions ("1 large (50 g)") first, keeping the other options after them.
    func addingPortions(_ portions: [(label: String, amount: Double)]) -> FoodProduct {
        guard let per100, !portions.isEmpty else { return self }
        var copy = self
        let existing = Set(servingOptions.map { $0.label.lowercased() })
        let added = portions
            .filter { $0.amount > 0 && !existing.contains($0.label.lowercased()) }
            .map { ServingOption(label: $0.label, facts: per100 * ($0.amount / 100)) }
        copy.servingOptions = added + servingOptions
        return copy
    }
}

struct ServingOption: Identifiable, Hashable {
    let label: String
    let facts: NutritionFacts
    var id: String { label }
}

/// Database nutrition is reported per 100 g for solids and per 100 ml for most drinks.
enum MeasureUnit: String {
    case grams = "g"
    case milliliters = "ml"

    /// Accepts the unit spellings USDA ("GRM", "MLT") and Open Food Facts ("g", "ml") use.
    init(apiValue: String?) {
        switch apiValue?.lowercased() {
        case "ml", "mlt", "milliliter", "millilitre": self = .milliliters
        default: self = .grams
        }
    }
}

extension FoodProduct {
    /// MyFitnessPal-style serving choices: the label servings first, then 100 g, 1 g and 1 oz
    /// (or 100 ml, 1 ml and 1 fl oz for drinks). Duplicate labels are dropped.
    static func servingOptions(per100: NutritionFacts,
                               unit: MeasureUnit,
                               servings: [(label: String, amount: Double)]) -> [ServingOption] {
        let standard: [(String, Double)] = unit == .grams
            ? [("100 g", 100), ("1 g", 1), ("1 oz (28.35 g)", 28.349523125)]
            : [("100 ml", 100), ("1 ml", 1), ("1 fl oz (29.57 ml)", 29.5735295625)]

        var seen = Set<String>()
        var options: [ServingOption] = []
        for (label, amount) in servings.map({ ($0.label, $0.amount) }) + standard where amount > 0 {
            guard seen.insert(label.lowercased()).inserted else { continue }
            options.append(ServingOption(label: label, facts: per100 * (amount / 100)))
        }
        return options
    }

    /// Recent foods from the diary, newest first, one per name + brand (like MFP's "History" tab).
    static func recents(from entries: [FoodEntry], limit: Int = 25) -> [FoodProduct] {
        var seen = Set<String>()
        var result: [FoodProduct] = []
        for entry in entries.sorted(by: { $0.date > $1.date }) {
            let key = "\(entry.name.lowercased())|\(entry.brand?.lowercased() ?? "")"
            guard seen.insert(key).inserted else { continue }
            result.append(FoodProduct(history: entry))
            if result.count == limit { break }
        }
        return result
    }

    init(history entry: FoodEntry) {
        self.init(id: "history|\(entry.name.lowercased())|\(entry.brand?.lowercased() ?? "")",
                  name: entry.name,
                  brand: entry.brand,
                  barcode: entry.barcode,
                  source: .history,
                  servingOptions: [ServingOption(label: entry.servingDescription, facts: entry.perServing)],
                  suggestedServings: entry.servings)
    }

    /// "30", "28.4", "1.5": no trailing zeros, independent of the device locale.
    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)
            .locale(Locale(identifier: "en_US_POSIX")))
    }

    /// USDA branded names come in ALL CAPS; "GREEK YOGURT" reads better as "Greek Yogurt".
    static func tidy(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let hasLowercase = text.contains { $0.isLowercase }
        return hasLowercase ? text : text.capitalized
    }
}

extension FoodEntry {
    /// Today's entries get the current time; past days are logged at noon so they sort sensibly.
    static func logDate(for day: Date, calendar: Calendar = .current) -> Date {
        calendar.isDateInToday(day) ? .now : calendar.startOfDay(for: day).addingTimeInterval(12 * 3600)
    }

    convenience init(product: FoodProduct, serving: ServingOption, servings: Double, meal: MealType, day: Date) {
        self.init(date: FoodEntry.logDate(for: day),
                  name: product.name,
                  brand: product.brand,
                  mealType: meal,
                  servings: servings,
                  servingDescription: serving.label,
                  perServing: serving.facts,
                  barcode: product.barcode)
    }
}
