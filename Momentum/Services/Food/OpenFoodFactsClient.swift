import Foundation

/// Open Food Facts: crowd-sourced, worldwide product database keyed by barcode. No API key,
/// but every request must send a descriptive User-Agent (see `FoodConfig.userAgent`).
struct OpenFoodFactsClient {
    var session: URLSession = .shared

    private static let fields = "code,product_name,brands,serving_size,serving_quantity,serving_quantity_unit,nutriments"

    func product(barcode: String) async throws -> FoodProduct? {
        var components = URLComponents(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json")!
        components.queryItems = [URLQueryItem(name: "fields", value: Self.fields)]

        // Unknown barcodes come back as HTTP 404 with `"status": 0`.
        guard let data = try await FoodHTTP.send(URLRequest(url: components.url!), session: session,
                                                 notFoundIsNil: true) else { return nil }
        return try Self.parseProduct(data, barcode: barcode)
    }

    // MARK: - Parsing

    /// Nil when the product is unknown or has no calorie data (we then offer to create it by hand).
    static func parseProduct(_ data: Data, barcode: String) throws -> FoodProduct? {
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard let product = response.product else { return nil }

        let n = product.nutriments ?? [:]
        func value(_ key: String) -> Double? { n[key]?.value }

        // energy_100g is always kJ; energy-kcal_100g is the label's kcal when present.
        guard let kcal = value("energy-kcal_100g") ?? value("energy_100g").map({ $0 / 4.184 }) else { return nil }

        // OFF stores sodium, cholesterol and potassium in grams. Salt = sodium × 2.5.
        let sodiumGrams = value("sodium_100g") ?? value("salt_100g").map { $0 / 2.5 }
        let per100 = NutritionFacts(
            calories: kcal,
            protein: value("proteins_100g") ?? 0,
            carbs: value("carbohydrates_100g") ?? 0,
            fat: value("fat_100g") ?? 0,
            fiber: value("fiber_100g") ?? 0,
            sugar: value("sugars_100g") ?? 0,
            saturatedFat: value("saturated-fat_100g") ?? 0,
            sodiumMg: (sodiumGrams ?? 0) * 1000,
            cholesterolMg: (value("cholesterol_100g") ?? 0) * 1000,
            potassiumMg: (value("potassium_100g") ?? 0) * 1000)

        let unit = MeasureUnit(apiValue: product.servingQuantityUnit)
        var servings: [(label: String, amount: Double)] = []
        if let quantity = product.servingQuantity?.value, quantity > 0 {
            let amountText = "\(FoodProduct.format(quantity)) \(unit.rawValue)"
            let text = product.servingSize?.trimmingCharacters(in: .whitespaces) ?? ""
            // "2 cookies (30 g)" is already a good label; a bare "30 g" becomes "1 serving (30 g)".
            let label = text.contains("(") ? text : "1 serving (\(text.isEmpty ? amountText : text))"
            servings.append((label, quantity))
        }

        return FoodProduct(id: "off-\(product.code ?? barcode)",
                           name: FoodProduct.tidy(product.productName) ?? "Unnamed product",
                           brand: product.brands?.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) },
                           barcode: product.code ?? barcode,
                           source: .openFoodFacts,
                           servingOptions: FoodProduct.servingOptions(per100: per100, unit: unit, servings: servings))
    }

    // MARK: - Wire types

    // `status` is skipped on purpose: v2 sends 0/1, v3 sends strings. A missing product is enough.
    struct Response: Decodable {
        let product: Product?
    }

    struct Product: Decodable {
        let code: String?
        let productName: String?
        let brands: String?
        let servingSize: String?
        let servingQuantity: LenientDouble?
        let servingQuantityUnit: String?
        let nutriments: [String: LenientDouble]?

        enum CodingKeys: String, CodingKey {
            case code, brands, nutriments
            case productName = "product_name"
            case servingSize = "serving_size"
            case servingQuantity = "serving_quantity"
            case servingQuantityUnit = "serving_quantity_unit"
        }
    }
}
