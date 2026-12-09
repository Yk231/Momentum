import Foundation

/// USDA FoodData Central: generic foods (Foundation, SR Legacy, FNDDS survey foods)
/// and ~400k US branded products. Search results report nutrients per 100 g (or 100 ml).
struct USDAFoodClient {
    var session: URLSession = .shared
    var apiKey: String = FoodConfig.usdaAPIKey

    private static let endpoint = URL(string: "https://api.nal.usda.gov/fdc/v1/foods/search")!
    static let allDataTypes = ["Foundation", "SR Legacy", "Survey (FNDDS)", "Branded"]
    /// Lab-analyzed or survey foods (not manufacturer labels).
    static let genericDataTypes: Set<String> = ["Foundation", "SR Legacy", "Survey (FNDDS)"]

    func search(_ query: String, dataTypes: [String] = allDataTypes,
                pageSize: Int = FoodConfig.searchPageSize) async throws -> [FoodProduct] {
        var components = URLComponents(url: Self.endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "api_key", value: apiKey)]

        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Fetch extra so ranking and the plausibility filter still leave a full page.
        request.httpBody = try JSONEncoder().encode(SearchBody(query: query, dataType: dataTypes,
                                                               pageSize: min(pageSize * 2, 50)))

        guard let data = try await FoodHTTP.send(request, session: session) else { return [] }
        return Array(Self.ranked(try Self.parseSearch(data), for: query).prefix(pageSize))
    }

    /// Household portions ("1 large (50 g)") for a generic food. Search results don't include
    /// them, so without this generic foods could only be logged per gram.
    func portions(fdcId: Int) async throws -> [(label: String, amount: Double)] {
        var components = URLComponents(string: "https://api.nal.usda.gov/fdc/v1/food/\(fdcId)")!
        components.queryItems = [URLQueryItem(name: "api_key", value: apiKey)]
        guard let data = try await FoodHTTP.send(URLRequest(url: components.url!), session: session,
                                                 notFoundIsNil: true) else { return [] }
        return Self.parsePortions(data)
    }

    /// Branded foods carry a `gtinUpc`; searching the digits finds them.
    func product(barcode: String) async throws -> FoodProduct? {
        try await search(barcode, dataTypes: ["Branded"], pageSize: 10)
            .first { Barcode.matches($0.barcode ?? "", barcode) }
    }

    private struct SearchBody: Encodable {
        let query: String
        let dataType: [String]
        let pageSize: Int
        /// USDA's default matches ANY word, so "chicken breast" also returned breast-milk products.
        var requireAllWords = true
    }

    // MARK: - Ranking

    /// USDA's own order puts odd branded items first. Prefer: names that start with the query,
    /// names containing every query word, generic foods over branded, then shorter names
    /// ("Egg, whole, raw" before "Egg salad sandwich on wheat").
    static func ranked(_ products: [FoodProduct], for query: String) -> [FoodProduct] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        let words = q.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)

        func score(_ product: FoodProduct) -> Double {
            let name = product.name.lowercased()
            let nameWords = Set(name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
            var score = 0.0
            if name.hasPrefix(q) { score += 3 }
            if words.allSatisfy({ word in nameWords.contains { $0.hasPrefix(word) } }) { score += 2 }
            if product.isGeneric { score += 2 }
            score -= Double(name.count) / 40
            return score
        }

        // Drop exact duplicates (same name, brand and calories), which branded data is full of.
        var seen = Set<String>()
        let unique = products.filter { product in
            let kcal = product.per100.map { Int($0.calories.rounded()) } ?? -1
            return seen.insert("\(product.name.lowercased())|\(product.brand?.lowercased() ?? "")|\(kcal)").inserted
        }
        return unique.enumerated()
            .sorted { lhs, rhs in
                let (a, b) = (score(lhs.element), score(rhs.element))
                return a != b ? a > b : lhs.offset < rhs.offset   // stable for ties
            }
            .map(\.element)
    }

    /// Rejects physically impossible entries (bad branded label data): more than ~9 kcal/g,
    /// macros over 100 g per 100 g, or calories far from what the macros add up to.
    static func isPlausible(_ per100: NutritionFacts) -> Bool {
        let macros = per100.protein + per100.carbs + per100.fat
        guard per100.calories >= 0, per100.calories <= 950, macros <= 105 else { return false }
        let fromMacros = per100.protein * 4 + per100.carbs * 4 + per100.fat * 9
        guard fromMacros > 0 else { return true }   // e.g. spirits, water, black coffee
        // Loose on purpose: fiber, alcohol and sugar alcohols legitimately shift calories.
        return abs(per100.calories - fromMacros) <= max(50, 0.5 * max(per100.calories, fromMacros))
    }

    // MARK: - Parsing

    static func parseSearch(_ data: Data) throws -> [FoodProduct] {
        let response = try JSONDecoder().decode(SearchResponse.self, from: data)
        return (response.foods ?? []).compactMap(product(from:))
    }

    /// Nil when the food has no calorie value, since it can't be logged meaningfully.
    static func product(from food: Food) -> FoodProduct? {
        let nutrients = food.foodNutrients ?? []
        func amount(_ ids: [Int], _ numbers: [String]) -> Double? {
            for (id, number) in zip(ids, numbers) {
                if let match = nutrients.first(where: { $0.nutrientId == id || $0.nutrientNumber == number }),
                   let value = match.value?.value { return value }
            }
            return nil
        }

        // Energy: kcal (1008), then the Atwater kcal values Foundation foods use, then kJ.
        let kcal = nutrients.first {
            ([1008, 2047, 2048].contains($0.nutrientId ?? 0) || ["208", "957", "958"].contains($0.nutrientNumber ?? ""))
                && $0.unitName?.uppercased() == "KCAL"
        }?.value?.value ?? amount([1062], ["268"]).map { $0 / 4.184 }
        guard let kcal else { return nil }

        let per100 = NutritionFacts(
            calories: kcal,
            protein: amount([1003], ["203"]) ?? 0,
            carbs: amount([1005], ["205"]) ?? 0,
            fat: amount([1004], ["204"]) ?? 0,
            fiber: amount([1079], ["291"]) ?? 0,
            sugar: amount([2000, 1063], ["269", "269.3"]) ?? 0,
            saturatedFat: amount([1258], ["606"]) ?? 0,
            sodiumMg: amount([1093], ["307"]) ?? 0,
            cholesterolMg: amount([1253], ["601"]) ?? 0,
            potassiumMg: amount([1092], ["306"]) ?? 0)
        guard isPlausible(per100) else { return nil }

        let unit = MeasureUnit(apiValue: food.servingSizeUnit)
        var servings: [(label: String, amount: Double)] = []

        if let size = food.servingSize?.value, size > 0 {
            let amountText = "\(FoodProduct.format(size)) \(unit.rawValue)"
            let household = FoodProduct.tidy(food.householdServingFullText)?.lowercased()
            servings.append((household.map { "\($0) (\(amountText))" } ?? "1 serving (\(amountText))", size))
        }
        for measure in food.foodMeasures ?? [] {
            guard let grams = measure.gramWeight?.value, grams > 0,
                  let text = FoodProduct.tidy(measure.disseminationText),
                  !text.localizedCaseInsensitiveContains("quantity not specified") else { continue }
            servings.append(("\(text) (\(FoodProduct.format(grams)) g)", grams))
            if servings.count >= 6 { break }
        }

        let brand = FoodProduct.tidy(food.brandName) ?? FoodProduct.tidy(food.brandOwner)
        var product = FoodProduct(id: "usda-\(food.fdcId)",
                                  name: FoodProduct.tidy(food.description) ?? "Unnamed food",
                                  brand: brand,
                                  barcode: food.gtinUpc?.trimmingCharacters(in: .whitespaces),
                                  source: .usda,
                                  servingOptions: FoodProduct.servingOptions(per100: per100, unit: unit, servings: servings))
        product.fdcId = food.fdcId
        product.isGeneric = genericDataTypes.contains(food.dataType ?? "")
        product.per100 = per100
        return product
    }

    static func parsePortions(_ data: Data) -> [(label: String, amount: Double)] {
        guard let details = try? JSONDecoder().decode(Details.self, from: data) else { return [] }
        return (details.foodPortions ?? [])
            .sorted { ($0.sequenceNumber ?? .max) < ($1.sequenceNumber ?? .max) }
            .compactMap { portion in
                guard let grams = portion.gramWeight?.value, grams > 0,
                      let text = portionText(portion) else { return nil }
                return ("\(text) (\(FoodProduct.format(grams)) g)", grams)
            }
    }

    /// SR Legacy puts the description in `modifier` ("large", "cup, chopped") with an
    /// "undetermined" unit; Foundation uses a real unit name; FNDDS uses `portionDescription`.
    static func portionText(_ portion: Portion) -> String? {
        if let description = FoodProduct.tidy(portion.portionDescription),
           !description.localizedCaseInsensitiveContains("quantity not specified") {
            return description
        }
        let amount = portion.amount?.value.map(FoodProduct.format) ?? "1"
        let unit = portion.measureUnit?.name.flatMap { $0 == "undetermined" ? nil : $0 } ?? ""
        let modifier = portion.modifier?.trimmingCharacters(in: .whitespaces) ?? ""
        let rest = [unit, modifier].filter { !$0.isEmpty && Double($0) == nil }.joined(separator: " ")
        return rest.isEmpty ? nil : "\(amount) \(rest)"
    }

    // MARK: - Wire types (only the fields we use)

    struct Details: Decodable {
        let foodPortions: [Portion]?
    }

    struct Portion: Decodable {
        struct Unit: Decodable { let name: String? }
        let amount: LenientDouble?
        let gramWeight: LenientDouble?
        let modifier: String?
        let portionDescription: String?
        let measureUnit: Unit?
        let sequenceNumber: Int?
    }

    struct SearchResponse: Decodable {
        let foods: [Food]?
    }

    struct Food: Decodable {
        let fdcId: Int
        let description: String?
        let dataType: String?
        let brandOwner: String?
        let brandName: String?
        let gtinUpc: String?
        let servingSize: LenientDouble?
        let servingSizeUnit: String?
        let householdServingFullText: String?
        let foodNutrients: [Nutrient]?
        let foodMeasures: [Measure]?
    }

    struct Nutrient: Decodable {
        let nutrientId: Int?
        let nutrientNumber: String?
        let unitName: String?
        let value: LenientDouble?
    }

    struct Measure: Decodable {
        let disseminationText: String?
        let gramWeight: LenientDouble?
    }
}
