import Foundation
import Observation

/// State for the Add Food search box and barcode lookups.
@MainActor
@Observable
final class FoodSearchModel {
    enum Phase {
        case idle, loading, loaded
        case failed(String)
    }

    var query = ""
    private(set) var results: [FoodProduct] = []
    private(set) var phase: Phase = .idle

    private let database: any FoodDatabase

    init(database: any FoodDatabase = LiveFoodDatabase()) {
        self.database = database
    }

    var isFailed: Bool {
        if case .failed = phase { return true }
        return false
    }

    var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Run from `.task(id: query)`. SwiftUI cancels the previous task whenever the query changes,
    /// so the sleep acts as a debounce: only a pause in typing actually hits the network.
    func runSearch(debounce: Bool = true) async {
        let query = trimmedQuery
        guard query.count >= 2 else {
            results = []
            phase = .idle
            return
        }

        do {
            if debounce { try await Task.sleep(for: .milliseconds(350)) }
            phase = .loading
            let found = try await database.search(query)
            try Task.checkCancellation()
            results = found
            phase = .loaded
        } catch is CancellationError {
            // A newer query replaced this one.
        } catch let error as URLError where error.code == .cancelled {
            // Same: the request was cancelled along with its task.
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func lookup(barcode: String) async throws -> FoodProduct? {
        try await database.lookup(barcode: barcode)
    }
}
