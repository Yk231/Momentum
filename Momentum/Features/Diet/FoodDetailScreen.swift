import SwiftUI
import SwiftData

/// Pick a serving size and amount, see the macros update live, then add to the diary.
struct FoodDetailScreen: View {
    /// State so household portions can be added after they load.
    @State private var product: FoodProduct
    private let database: any FoodDatabase
    let meal: MealType
    let day: Date
    let onLogged: () -> Void

    @Environment(\.modelContext) private var context
    @State private var servingID: String
    /// Text, not a Double binding: `TextField(value:format:)` only commits on Return/blur,
    /// so tapping Add straight after typing would log the old amount.
    @State private var servingsText: String

    init(product: FoodProduct, meal: MealType, day: Date,
         database: any FoodDatabase = LiveFoodDatabase(), onLogged: @escaping () -> Void) {
        _product = State(initialValue: product)
        self.database = database
        self.meal = meal
        self.day = day
        self.onLogged = onLogged
        _servingID = State(initialValue: product.defaultServing?.id ?? "")
        _servingsText = State(initialValue: FoodProduct.format(product.suggestedServings))
    }

    private var serving: ServingOption? {
        product.servingOptions.first { $0.id == servingID } ?? product.defaultServing
    }

    private var servings: Double? {
        guard let value = Double(servingsText.replacingOccurrences(of: ",", with: ".")), value > 0 else { return nil }
        return value
    }

    private var total: NutritionFacts { (serving?.facts ?? .zero) * (servings ?? 0) }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.name).font(.headline)
                    if let brand = product.brand {
                        Text(brand).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            } footer: {
                Text(product.source.label)
            }

            Section {
                if product.servingOptions.count > 1 {
                    Picker("Serving size", selection: $servingID) {
                        ForEach(product.servingOptions) { Text($0.label).tag($0.id) }
                    }
                } else {
                    LabeledContent("Serving size", value: serving?.label ?? "—")
                }
                HStack {
                    Text("Number of servings")
                    Spacer()
                    TextField("1", text: $servingsText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(maxWidth: 80)
                }
            }

            Section { MacroSummary(facts: total) }

            Section("Nutrition") {
                nutrientRow("Fiber", total.fiber, "g")
                nutrientRow("Sugar", total.sugar, "g")
                nutrientRow("Saturated fat", total.saturatedFat, "g")
                nutrientRow("Sodium", total.sodiumMg, "mg")
                nutrientRow("Cholesterol", total.cholesterolMg, "mg")
                nutrientRow("Potassium", total.potassiumMg, "mg")
            }
        }
        .task { await loadPortions() }
        .navigationTitle("Add Food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", action: log).disabled(serving == nil || servings == nil)
            }
        }
    }

    private func nutrientRow(_ name: String, _ value: Double, _ unit: String) -> some View {
        LabeledContent(name) {
            Text("\(FoodProduct.format(value)) \(unit)").monospacedDigit()
        }
    }

    /// Generic foods arrive with only 100 g / 1 g / 1 oz options. Fetch real portions and,
    /// if the user hasn't picked a serving yet, switch to the first one ("1 large").
    private func loadPortions() async {
        let initialServing = servingID
        guard let portions = try? await database.portions(for: product), !portions.isEmpty else { return }
        product = product.addingPortions(portions)
        if servingID == initialServing, let first = product.defaultServing {
            servingID = first.id
        }
    }

    private func log() {
        guard let serving, let servings else { return }
        context.insert(FoodEntry(product: product, serving: serving, servings: servings, meal: meal, day: day))
        onLogged()
    }
}

/// Calories plus a carbs / fat / protein split, like MFP's food detail header.
struct MacroSummary: View {
    let facts: NutritionFacts

    private var macroCalories: Double { facts.carbs * 4 + facts.fat * 9 + facts.protein * 4 }

    var body: some View {
        HStack {
            column(value: "\(Int(facts.calories.rounded()))", label: "Calories", percent: nil, color: .primary)
            column(value: grams(facts.carbs), label: "Carbs", percent: share(facts.carbs * 4), color: .teal)
            column(value: grams(facts.fat), label: "Fat", percent: share(facts.fat * 9), color: .purple)
            column(value: grams(facts.protein), label: "Protein", percent: share(facts.protein * 4), color: .orange)
        }
        .padding(.vertical, 6)
    }

    private func grams(_ value: Double) -> String { "\(FoodProduct.format(value)) g" }

    private func share(_ kcal: Double) -> Int? {
        macroCalories > 0 ? Int((kcal / macroCalories * 100).rounded()) : nil
    }

    private func column(value: String, label: String, percent: Int?, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(percent.map { "\($0)%" } ?? " ")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color)
            Text(value).font(.headline).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
