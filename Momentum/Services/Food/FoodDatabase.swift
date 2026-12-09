import Foundation

/// The food database the Add Food screen talks to. A protocol so previews and tests can stub it.
protocol FoodDatabase {
    func search(_ query: String) async throws -> [FoodProduct]
    /// Returns nil when no source knows the barcode.
    func lookup(barcode: String) async throws -> FoodProduct?
    /// Household portions for a food, when the source has them separately from search.
    func portions(for product: FoodProduct) async throws -> [(label: String, amount: Double)]
}

extension FoodDatabase {
    func portions(for product: FoodProduct) async throws -> [(label: String, amount: Double)] { [] }
}

/// Search goes to USDA (generic + US branded foods). Barcodes go to Open Food Facts first
/// (best barcode coverage, worldwide), then to USDA's branded foods, which carry UPCs too.
struct LiveFoodDatabase: FoodDatabase {
    var usda = USDAFoodClient()
    var openFoodFacts = OpenFoodFactsClient()

    func search(_ query: String) async throws -> [FoodProduct] {
        try await usda.search(query)
    }

    /// Only generic USDA foods need this; branded foods already carry their label serving.
    func portions(for product: FoodProduct) async throws -> [(label: String, amount: Double)] {
        guard product.isGeneric, let fdcId = product.fdcId else { return [] }
        return try await usda.portions(fdcId: fdcId)
    }

    func lookup(barcode: String) async throws -> FoodProduct? {
        var firstError: Error?

        for code in Barcode.lookupCandidates(barcode) {
            do {
                if let product = try await openFoodFacts.product(barcode: code) { return product }
            } catch {
                firstError = firstError ?? error
                break // Same host for every candidate; no point retrying it.
            }
        }

        do {
            return try await usda.product(barcode: barcode)
        } catch {
            throw firstError ?? error
        }
    }
}

enum FoodDatabaseError: LocalizedError {
    case rateLimited
    case server(status: Int)

    var errorDescription: String? {
        switch self {
        case .rateLimited:
            "The food database is busy (rate limit). Try again in a minute."
        case .server(let status):
            "The food database returned an error (\(status)). Try again later."
        }
    }
}

/// Minimal HTTP helper shared by the food clients.
enum FoodHTTP {
    static func send(_ request: URLRequest, session: URLSession = .shared,
                     notFoundIsNil: Bool = false) async throws -> Data? {
        var request = request
        request.setValue(FoodConfig.userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300: return data
        case 404 where notFoundIsNil: return nil
        case 429: throw FoodDatabaseError.rateLimited
        default: throw FoodDatabaseError.server(status: status)
        }
    }
}

/// Decodes a number that APIs sometimes send as a string ("30") and never fails,
/// so one odd field can't throw away a whole product.
struct LenientDouble: Decodable, Hashable {
    let value: Double?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
        } else if let text = try? container.decode(String.self) {
            value = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        } else {
            value = nil
        }
    }
}
