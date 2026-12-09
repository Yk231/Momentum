import SwiftUI
import SwiftData

/// MyFitnessPal-style diary: calories remaining, meals, nutrients, with day navigation.
struct DietScreen: View {
    @Environment(\.modelContext) private var context
    @Query private var foods: [FoodEntry]
    @Query(sort: \Goal.updatedAt, order: .reverse) private var goals: [Goal]

    @Binding var day: Date
    @State private var addingToMeal: MealType?
    @State private var showingGoals = false

    private var dayFoods: [FoodEntry] {
        foods.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
    }

    private var targets: MacroTargets { MacroTargets(goal: goals.first) }

    var body: some View {
        let dayTotals = dayFoods.totals

        NavigationStack {
            List {
                Section {
                    CaloriesRemainingRow(goal: targets.calories, food: dayTotals.calories)
                }

                ForEach(MealType.allCases) { meal in
                    let items = dayFoods.filter { $0.mealType == meal }.sorted { $0.date < $1.date }

                    Section {
                        ForEach(items) { FoodRow(food: $0) }
                            .onDelete { offsets in
                                for index in offsets { context.delete(items[index]) }
                            }
                        Button { addingToMeal = meal } label: {
                            Label("Add food", systemImage: "plus.circle.fill")
                        }
                    } header: {
                        HStack {
                            Text(meal.title)
                            Spacer()
                            Text("\(Int(items.totals.calories.rounded())) kcal").monospacedDigit()
                        }
                    }
                }

                Section {
                    ForEach(dayTotals.lines(targets: targets)) { NutrientRow(line: $0) }
                } header: {
                    Text("Nutrients")
                } footer: {
                    Text("Micronutrient targets are FDA Daily Values.")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { DayNavigator(day: $day) }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingGoals = true } label: { Image(systemName: "target") }
                        .accessibilityLabel("Edit goals")
                }
            }
            .sheet(item: $addingToMeal) { meal in
                AddFoodSheet(meal: meal, day: day)
            }
            .sheet(isPresented: $showingGoals) {
                GoalsSheet(goal: goals.first)
            }
        }
    }
}

struct DayNavigator: View {
    @Binding var day: Date
    private let calendar = Calendar.current

    private var title: String {
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    var body: some View {
        HStack(spacing: 16) {
            Button { shift(by: -1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Previous day")
            Text(title)
                .font(.headline)
                .frame(minWidth: 110)
            Button { shift(by: 1) } label: { Image(systemName: "chevron.right") }
                .disabled(calendar.isDateInToday(day))
                .accessibilityLabel("Next day")
        }
    }

    private func shift(by days: Int) {
        if let newDay = calendar.date(byAdding: .day, value: days, to: day) { day = newDay }
    }
}

/// "Goal − Food = Remaining", like MyFitnessPal's diary header.
struct CaloriesRemainingRow: View {
    let goal: Double
    let food: Double

    private var remaining: Double { goal - food }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Calories remaining").font(.subheadline.weight(.semibold))
            HStack(alignment: .top) {
                term(goal, "Goal")
                Text("−").foregroundStyle(.secondary)
                term(food, "Food")
                Text("=").foregroundStyle(.secondary)
                term(remaining, "Remaining", color: remaining < 0 ? .red : .green)
            }
        }
        .padding(.vertical, 4)
    }

    private func term(_ value: Double, _ label: String, color: Color = .primary) -> some View {
        VStack(spacing: 2) {
            Text("\(Int(value.rounded()))")
                .font(.title3.bold())
                .monospacedDigit()
                .foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct FoodRow: View {
    let food: FoodEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(Int(food.totals.calories.rounded()))")
                .monospacedDigit()
        }
    }

    private var subtitle: String {
        let amount = "\(food.servings.formatted(.number.precision(.fractionLength(0...2)))) × \(food.servingDescription)"
        guard let brand = food.brand, !brand.isEmpty else { return amount }
        return "\(brand), \(amount)"
    }
}

struct NutrientRow: View {
    let line: NutrientLine

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(line.name)
                Spacer()
                Group {
                    if let target = line.target {
                        Text("\(Int(line.value.rounded())) / \(Int(target)) \(line.unit)")
                    } else {
                        Text("\(Int(line.value.rounded())) \(line.unit)")
                    }
                }
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
            if let target = line.target, target > 0 {
                ProgressView(value: min(line.value, target), total: target)
                    .tint(line.value > target ? .orange : .green)
            }
        }
        .font(.subheadline)
    }
}

#Preview {
    DietScreen(day: .constant(Date.now.startOfDay))
        .modelContainer(for: AppSchema.models, inMemory: true)
}
