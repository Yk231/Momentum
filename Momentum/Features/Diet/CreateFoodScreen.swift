import SwiftUI
import SwiftData

/// Manual entry for foods the databases don't have (MFP's "Create a food").
/// When opened from a failed scan it keeps the barcode, so the next scan finds this food.
struct CreateFoodScreen: View {
    let meal: MealType
    let day: Date
    let barcode: String?
    let onLogged: () -> Void

    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var brand = ""
    @State private var servingDescription = "1 serving"
    @State private var servings = 1.0
    @State private var facts = NutritionFacts()
    @State private var showMicronutrients = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        Form {
            Section {
                TextField("Food name", text: $name)
                TextField("Brand (optional)", text: $brand)
                if let barcode {
                    LabeledContent("Barcode", value: barcode)
                }
            }

            Section("Serving") {
                TextField("Serving size (e.g. 1 cup, 100 g)", text: $servingDescription)
                Stepper(value: $servings, in: 0.25...20, step: 0.25) {
                    HStack {
                        Text("Servings")
                        Spacer()
                        Text(servings.formatted(.number.precision(.fractionLength(0...2))))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Per serving") {
                NumberField(title: "Calories", value: $facts.calories, unit: "kcal")
                NumberField(title: "Protein", value: $facts.protein, unit: "g")
                NumberField(title: "Carbs", value: $facts.carbs, unit: "g")
                NumberField(title: "Fat", value: $facts.fat, unit: "g")
            }

            Section {
                DisclosureGroup("Micronutrients", isExpanded: $showMicronutrients) {
                    NumberField(title: "Fiber", value: $facts.fiber, unit: "g")
                    NumberField(title: "Sugar", value: $facts.sugar, unit: "g")
                    NumberField(title: "Saturated fat", value: $facts.saturatedFat, unit: "g")
                    NumberField(title: "Sodium", value: $facts.sodiumMg, unit: "mg")
                    NumberField(title: "Cholesterol", value: $facts.cholesterolMg, unit: "mg")
                    NumberField(title: "Potassium", value: $facts.potassiumMg, unit: "mg")
                }
            }

            Section {
                LabeledContent("Total") {
                    Text("\(Int((facts.calories * servings).rounded())) kcal").monospacedDigit()
                }
            }
        }
        .navigationTitle("Create Food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", action: save).disabled(trimmedName.isEmpty)
            }
        }
    }

    private func save() {
        let trimmedBrand = brand.trimmingCharacters(in: .whitespaces)
        context.insert(FoodEntry(date: FoodEntry.logDate(for: day),
                                 name: trimmedName,
                                 brand: trimmedBrand.isEmpty ? nil : trimmedBrand,
                                 mealType: meal,
                                 servings: servings,
                                 servingDescription: servingDescription,
                                 perServing: facts,
                                 barcode: barcode))
        onLogged()
    }
}
