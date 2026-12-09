import SwiftUI
import SwiftData

struct GoalsSheet: View {
    let goal: Goal?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var calories: Double
    @State private var protein: Double
    @State private var carbs: Double
    @State private var fat: Double
    private static let minimumCalories = 1200.0
    
    
    @State private var age: Double
    @State private var weight: Double
    @State private var height: Double
    @State private var bodyFat: Double
    @State private var sex: Sex
    @State private var activity: ActivityLevel
    private var tdee: Double? {
        TDEECalculator.tdee(weightLb: weight, heightIn: height, age: age, sex: sex,
                            bodyFatPercent: bodyFat, activity: activity)
    }
    

    init(goal: Goal?) {
        self.goal = goal
        let targets = MacroTargets(goal: goal)
        _calories = State(initialValue: targets.calories)
        _protein = State(initialValue: targets.protein)
        _carbs = State(initialValue: targets.carbs)
        _fat = State(initialValue: targets.fat)
        
        _age = State(initialValue: 20)
        _weight = State(initialValue: 170)
        _height = State(initialValue: 70)
        _bodyFat = State(initialValue: 0)
        _sex = State(initialValue: .male)
        _activity = State(initialValue: .moderate)

    }

    private var caloriesFromMacros: Double { protein * 4 + carbs * 4 + fat * 9 }
    private var isValid: Bool { calories >= Self.minimumCalories && protein >= 0 && carbs >= 0 && fat >= 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberField(title: "Calories", value: $calories, unit: "kcal")
                    NumberField(title: "Protein", value: $protein, unit: "g")
                    NumberField(title: "Carbs", value: $carbs, unit: "g")
                    NumberField(title: "Fat", value: $fat, unit: "g")
                }
                header: {
                    Text("Daily Targets")
                } footer: {
                    Text("You should always aim for .8-1.2g of protein and .3-.5g per lb of bodyweight.")
                }


                Section {
                    LabeledContent("Calories from macros") {
                        Text("\(Int(caloriesFromMacros.rounded())) kcal").monospacedDigit()
                    }
                } footer: {
                    Text("Protein and carbs have 4 kcal per gram, fat has 9. Minimum calorie target is \(Int(Self.minimumCalories)) kcal.")
                }
            
                Section {
                    Picker("Sex", selection: $sex) {
                        ForEach(Sex.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    NumberField(title: "Age", value: $age, unit: "years")
                    NumberField(title: "Weight", value: $weight, unit: "lbs")
                    NumberField(title: "Height", value: $height, unit: "in")
                    NumberField(title: "Body Fat %", value: $bodyFat, unit: "%")
                    Picker("Activity", selection: $activity) {
                        ForEach(ActivityLevel.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("TDEE Calculator")
                } footer: {
                    Text("TDEE (Total Daily Energy Expenditure) is how many calories you burn per day. Leave body fat at 0 if you don't know it.")
                }

                Section {
                    LabeledContent("Maintenance calories") {
                        Text(tdee.map { "\(Int($0.rounded())) kcal" } ?? "—").monospacedDigit()
                    }
                    Button("Use as calorie target") {
                        if let tdee {
                            calories = tdee.rounded()
                            protein = weight.rounded()
                            fat = (weight * 0.35).rounded()
                        }
                    }
                    .disabled(tdee == nil)
                }
            }
            .navigationTitle("Goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!isValid)
                }
            }
        }
    }

    private func save() {
        let kcal = Int(calories.rounded())
        let p = Int(protein.rounded())
        let c = Int(carbs.rounded())
        let f = Int(fat.rounded())

        if let goal {
            goal.dailyCalories = kcal
            goal.proteinGrams = p
            goal.carbsGrams = c
            goal.fatGrams = f
            goal.updatedAt = .now
        } else {
            context.insert(Goal(dailyCalories: kcal, proteinGrams: p, carbsGrams: c, fatGrams: f))
        }
        dismiss()
    }
}
