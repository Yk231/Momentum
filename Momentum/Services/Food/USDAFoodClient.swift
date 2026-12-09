import Foundation

/// USDA FoodData Central: generic foods (Foundation, SR Legacy, FNDDS survey foods)
/// and ~400k US branded products. Search results report nutrients per 100 g (or 100 ml).
struct USDAFoodClient {
    var session: URLSession = .shared
    var apiKey: String = FoodConfig.usdaAPIKey

    private static let endpoint = URL(string: "https://api.nal.usda.gov/fdc/v1/foods/search")!
    static let allDataTypes = ["Foundation", "SR Legacy", "Survey (FNDDS)", "Branded"]

    func search(_ query: String, dataTypes: [String] = allDataTypes,
                pageSize: Int = FoodConfig.searchPageSize) async throws -> [FoodProduct] {
        var components = URLComponents(url: Self.endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "api_key", value: apiKey)]

        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(SearchBody(query: query, dataType: dataTypes, pageSize: pageSize))

        guard let data = try await FoodHTTP.send(request, session: session) else { return [] }
        return try Self.parseSearch(data)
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
        return FoodProduct(id: "usda-\(food.fdcId)",
                           name: FoodProduct.tidy(food.description) ?? "Unnamed food",
                           brand: brand,
                           barcode: food.gtinUpc?.trimmingCharacters(in: .whitespaces),
                           source: .usda,
                           servingOptions: FoodProduct.servingOptions(per100: per100, unit: unit, servings: servings))
    }

    // MARK: - Wire types (only the fields we use)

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
