import SwiftUI
import SwiftData

enum AddFoodRoute: Hashable {
    case product(FoodProduct)
    case create(barcode: String?)
}

/// MyFitnessPal-style "Add food": search the food database, scan a barcode, pick a recent food,
/// or create one by hand. Every path ends in `FoodDetailScreen` or `CreateFoodScreen`.
struct AddFoodSheet: View {
    let meal: MealType
    let day: Date

    @Environment(\.dismiss) private var dismiss
    @Query(Self.historyDescriptor) private var history: [FoodEntry]

    @State private var model = FoodSearchModel()
    @State private var path: [AddFoodRoute] = []
    @State private var showingScanner = false
    @State private var scannedCode: String?
    @State private var isLookingUp = false
    @State private var notFoundBarcode: String?
    @State private var lookupError: String?

    /// Recent foods only need the latest few hundred entries, not the whole diary.
    private static var historyDescriptor: FetchDescriptor<FoodEntry> {
        var descriptor = FetchDescriptor<FoodEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 300
        return descriptor
    }

    private var myFoodMatches: [FoodProduct] {
        let query = model.trimmedQuery
        return FoodProduct.recents(from: history, limit: 300)
            .filter { $0.name.localizedStandardContains(query) || ($0.brand?.localizedStandardContains(query) ?? false) }
            .prefix(5)
            .map { $0 }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if model.trimmedQuery.isEmpty {
                    startSections
                } else {
                    searchSections
                }
            }
            .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search foods")
            .autocorrectionDisabled()
            .task(id: model.query) { await model.runSearch() }
            .navigationTitle("Add to \(meal.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingScanner = true } label: { Image(systemName: "barcode.viewfinder") }
                        .accessibilityLabel("Scan barcode")
                }
            }
            .navigationDestination(for: AddFoodRoute.self) { route in
                switch route {
                case .product(let product):
                    FoodDetailScreen(product: product, meal: meal, day: day) { dismiss() }
                case .create(let barcode):
                    CreateFoodScreen(meal: meal, day: day, barcode: barcode) { dismiss() }
                }
            }
            // Look up in onDismiss, not in the scan callback, so the navigation push
            // doesn't race the sheet's dismiss animation.
            .sheet(isPresented: $showingScanner, onDismiss: {
                guard let code = scannedCode else { return }
                scannedCode = nil
                Task { await lookUp(code) }
            }) {
                BarcodeScannerSheet { code in
                    scannedCode = code
                    showingScanner = false
                }
            }
            .overlay {
                if isLookingUp {
                    ProgressView("Looking up barcode…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .alert("Food not found", isPresented: isPresent($notFoundBarcode), presenting: notFoundBarcode) { code in
                Button("Create food") { path.append(.create(barcode: code)) }
                Button("Cancel", role: .cancel) {}
            } message: { code in
                Text("Nothing matches barcode \(code). Add it yourself and it will come up the next time you scan it.")
            }
            .alert("Couldn't look up barcode", isPresented: isPresent($lookupError), presenting: lookupError) { _ in
                Button("OK", role: .cancel) {}
            } message: { Text($0) }
        }
    }

    // MARK: - Sections

    @ViewBuilder private var startSections: some View {
        Section {
            Button { showingScanner = true } label: {
                Label("Scan a barcode", systemImage: "barcode.viewfinder")
            }
            NavigationLink(value: AddFoodRoute.create(barcode: nil)) {
                Label("Create a food", systemImage: "square.and.pencil")
            }
        }

        let recents = FoodProduct.recents(from: history)
        Section("Recent") {
            if recents.isEmpty {
                Text("Foods you log will show up here for one-tap re-adding.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(recents) { productLink($0) }
            }
        }
    }

    @ViewBuilder private var searchSections: some View {
        let mine = myFoodMatches
        if !mine.isEmpty {
            Section("Your foods") { ForEach(mine) { productLink($0) } }
        }

        Section {
            switch model.phase {
            case .idle:
                Text("Keep typing to search…").foregroundStyle(.secondary)
            case .loading:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Searching…").foregroundStyle(.secondary)
                }
            case .failed(let message):
                VStack(alignment: .leading, spacing: 8) {
                    Label(message, systemImage: "wifi.exclamationmark").foregroundStyle(.secondary)
                    Button("Try again") { Task { await model.runSearch(debounce: false) } }
                }
            case .loaded where model.results.isEmpty:
                Text("No results for “\(model.trimmedQuery)”.").foregroundStyle(.secondary)
            case .loaded:
                EmptyView()
            }

            if !model.isFailed {
                ForEach(model.results) { productLink($0) }
            }

            NavigationLink(value: AddFoodRoute.create(barcode: nil)) {
                Label("Can't find it? Create a food", systemImage: "square.and.pencil")
            }
        } header: {
            Text("Food database")
        } footer: {
            Text("Data from USDA FoodData Central and Open Food Facts.")
        }
    }

    private func productLink(_ product: FoodProduct) -> some View {
        NavigationLink(value: AddFoodRoute.product(product)) {
            FoodProductRow(product: product)
        }
    }

    // MARK: - Barcode lookup

    private func lookUp(_ code: String) async {
        // Foods the user already logged with this barcode win: they've been checked by a human.
        if let local = history.first(where: { Barcode.matches($0.barcode ?? "", code) }) {
            path.append(.product(FoodProduct(history: local)))
            return
        }

        isLookingUp = true
        defer { isLookingUp = false }
        do {
            if let product = try await model.lookup(barcode: code) {
                path.append(.product(product))
            } else {
                notFoundBarcode = code
            }
        } catch {
            lookupError = error.localizedDescription
        }
    }

    private func isPresent(_ value: Binding<String?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}

struct FoodProductRow: View {
    let product: FoodProduct

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).lineLimit(2)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if let serving = product.defaultServing {
                Text("\(Int((serving.facts.calories * product.suggestedServings).rounded())) kcal")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if let brand = product.brand { parts.append(brand) }
        if let serving = product.defaultServing {
            let count = product.suggestedServings == 1 ? "" : "\(FoodProduct.format(product.suggestedServings)) × "
            parts.append(count + serving.label)
        }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    AddFoodSheet(meal: .breakfast, day: .now)
        .modelContainer(for: AppSchema.models, inMemory: true)
}
