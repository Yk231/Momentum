import SwiftUI

/// Confirmation card for anything the coach wants to save. Nothing is written until Save.
struct ProposalCard: View {
    let proposal: CoachProposal
    let status: ProposalStatus
    let unit: WeightUnit
    let onSave: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch proposal {
            case .food(let food): FoodLogDetails(proposal: food)
            case .workoutPlan(let plan): WorkoutPlanDetails(proposal: plan)
            case .dietTargets(let diet): DietTargetsDetails(proposal: diet, unit: unit)
            }
            footer
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.green.opacity(0.4)))
    }

    @ViewBuilder
    private var footer: some View {
        switch status {
        case .pending:
            HStack {
                Button("Dismiss", role: .cancel, action: onDismiss).buttonStyle(.bordered)
                Spacer()
                Button(saveTitle, action: onSave).buttonStyle(.borderedProminent).tint(.green)
            }
        case .saved:
            Label("Saved", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.subheadline.weight(.semibold))
        case .dismissed:
            Label("Dismissed", systemImage: "xmark.circle").foregroundStyle(.secondary).font(.subheadline)
        }
    }

    private var saveTitle: String {
        switch proposal {
        case .food: "Add to diary"
        case .workoutPlan: "Add routines"
        case .dietTargets: "Update goals"
        }
    }
}

private struct FoodLogDetails: View {
    let proposal: FoodLogProposal

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(Calendar.current.isDateInToday(proposal.day)
                  ? "Log food · Today"
                  : "Log food · \(proposal.day.formatted(.dateTime.weekday(.abbreviated).month().day()))",
                  systemImage: "fork.knife")
                .font(.headline)

            ForEach(proposal.items) { item in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                        Text("\(item.meal.title) · \(item.servings.formatted(.number.precision(.fractionLength(0...2)))) × \(item.servingDescription)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Int(item.total.calories.rounded())) kcal").monospacedDigit()
                }
            }

            Divider()
            let total = proposal.total
            HStack {
                Text("Total").bold()
                Spacer()
                Text("\(Int(total.calories.rounded())) kcal · P \(Int(total.protein.rounded())) · C \(Int(total.carbs.rounded())) · F \(Int(total.fat.rounded()))")
                    .monospacedDigit()
            }
            .font(.subheadline)
            Text("Nutrition values are AI estimates. Edit entries in the Diet tab after saving.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private struct WorkoutPlanDetails: View {
    let proposal: WorkoutPlanProposal

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(proposal.name, systemImage: "dumbbell").font(.headline)
            if let notes = proposal.notes {
                Text(notes).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(proposal.days) { day in
                VStack(alignment: .leading, spacing: 4) {
                    Text(day.name).font(.subheadline.weight(.semibold))
                    ForEach(day.movements) { movement in
                        HStack {
                            Text(movement.name)
                            Spacer()
                            Text("\(movement.sets) × \(movement.reps)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                    }
                }
            }
            Text("Adds \(proposal.days.count) new routine folder(s). Your existing routines stay as they are.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private struct DietTargetsDetails: View {
    let proposal: DietTargetsProposal
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("New daily targets", systemImage: "target").font(.headline)
            LabeledContent("Calories", value: "\(proposal.calories) kcal")
            LabeledContent("Protein", value: "\(proposal.protein) g")
            LabeledContent("Carbs", value: "\(proposal.carbs) g")
            LabeledContent("Fat", value: "\(proposal.fat) g")
            if let kg = proposal.targetWeightKg {
                LabeledContent("Target weight",
                               value: "\(unit.fromKg(kg).formatted(.number.precision(.fractionLength(0...1)))) \(unit.rawValue)")
            }
            if let rationale = proposal.rationale {
                Text(rationale).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(proposal.safetyNotes, id: \.self) { note in
                Label(note, systemImage: "shield.lefthalf.filled").font(.caption).foregroundStyle(.orange)
            }
        }
        .monospacedDigit()
    }
}
