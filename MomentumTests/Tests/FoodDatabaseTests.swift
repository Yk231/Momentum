import Testing
import Foundation
@testable import VivaLift

@MainActor
struct BarcodeTests {
    @Test func acceptsValidRetailCodes() {
        #expect(Barcode.normalize("3017624010701") == "3017624010701") // EAN-13 (Nutella)
        #expect(Barcode.normalize("036000291452") == "036000291452")   // UPC-A
        #expect(Barcode.normalize(" 0360 0029 1452 ") == "036000291452")
        #expect(Barcode.normalize("01234565") == "01234565")           // 8-digit: not check-digit validated
    }

    @Test func rejectsTyposAndJunk() {
        #expect(Barcode.normalize("3017624010702") == nil) // wrong check digit
        #expect(Barcode.normalize("12345") == nil)
        #expect(Barcode.normalize("ABC123456789") == nil)
        #expect(Barcode.normalize("") == nil)
    }

    @Test func upcAndEan13FormsAreTriedBothWays() {
        #expect(Barcode.lookupCandidates("0036000291452") == ["0036000291452", "036000291452"])
        #expect(Barcode.lookupCandidates("036000291452") == ["036000291452", "0036000291452"])
        #expect(Barcode.lookupCandidates("3017624010701") == ["3017624010701"])
    }

    @Test func matchingIgnoresLeadingZeros() {
        #expect(Barcode.matches("00036000291452", "036000291452"))
        #expect(!Barcode.matches("036000291452", "036000291453"))
        #expect(!Barcode.matches("", "0"))
    }
}

@MainActor
struct ServingOptionTests {
    private let per100 = NutritionFacts(calories: 200, protein: 10, carbs: 20, fat: 8)

    @Test func labelServingComesFirstThenStandardUnits() {
        let options = FoodProduct.servingOptions(per100: per100, unit: .grams,
                                                 servings: [("1 bar (40 g)", 40)])
        #expect(options.map(\.label) == ["1 bar (40 g)", "100 g", "1 g", "1 oz (28.35 g)"])
        #expect(abs(options[0].facts.calories - 80) < 1e-9)
        #expect(abs(options[0].facts.protein - 4) < 1e-9)
        #expect(abs(options[2].facts.calories - 2) < 1e-9)
    }

    @Test func drinksUseMilliliters() {
        let options = FoodProduct.servingOptions(per100: per100, unit: .milliliters, servings: [])
        #expect(options.map(\.label) == ["100 ml", "1 ml", "1 fl oz (29.57 ml)"])
    }

    @Test func duplicateAndZeroServingsAreDropped() {
        let options = FoodProduct.servingOptions(per100: per100, unit: .grams,
                                                 servings: [("100 g", 100), ("1 cup (0 g)", 0)])
        #expect(options.map(\.label) == ["100 g", "1 g", "1 oz (28.35 g)"])
    }

    @Test func formattingIsLocaleIndependent() {
        #expect(FoodProduct.format(30) == "30")
        #expect(FoodProduct.format(28.349) == "28.3")
        #expect(FoodProduct.format(1500) == "1500")
    }

    @Test func allCapsNamesAreTidied() {
        #expect(FoodProduct.tidy("GREEK YOGURT, PLAIN") == "Greek Yogurt, Plain")
        #expect(FoodProduct.tidy("Greek yogurt with FRUIT") == "Greek yogurt with FRUIT")
        #expect(FoodProduct.tidy("   ") == nil)
    }
}

@MainActor
struct USDAParsingTests {
    private let json = """
    {
      "totalHits": 3,
      "foods": [
        {
          "fdcId": 2345,
          "description": "PLAIN NONFAT GREEK YOGURT",
          "dataType": "Branded",
          "brandOwner": "Chobani, LLC",
          "brandName": "CHOBANI",
          "gtinUpc": "818290014153",
          "servingSize": 170,
          "servingSizeUnit": "g",
          "householdServingFullText": "1 CONTAINER",
          "foodNutrients": [
            { "nutrientId": 1003, "nutrientNumber": "203", "nutrientName": "Protein", "unitName": "G", "value": 9.41 },
            { "nutrientId": 1005, "nutrientNumber": "205", "unitName": "G", "value": 3.53 },
            { "nutrientId": 1004, "nutrientNumber": "204", "unitName": "G", "value": 0 },
            { "nutrientId": 1008, "nutrientNumber": "208", "unitName": "KCAL", "value": 53 },
            { "nutrientId": 2000, "nutrientNumber": "269", "unitName": "G", "value": 2.35 },
            { "nutrientId": 1093, "nutrientNumber": "307", "unitName": "MG", "value": 35 }
          ]
        },
        {
          "fdcId": 9001,
          "description": "Rice, white, cooked",
          "dataType": "Survey (FNDDS)",
          "foodNutrients": [
            { "nutrientId": 1008, "unitName": "KCAL", "value": 130 },
            { "nutrientId": 1003, "unitName": "G", "value": "2.7" }
          ],
          "foodMeasures": [
            { "disseminationText": "1 cup", "gramWeight": 158 },
            { "disseminationText": "Quantity not specified", "gramWeight": 158 },
            { "disseminationText": "1 oz, cooked", "gramWeight": 28.35 }
          ]
        },
        {
          "fdcId": 7,
          "description": "Mystery item with no energy",
          "foodNutrients": [ { "nutrientId": 1003, "unitName": "G", "value": 5 } ]
        }
      ]
    }
    """

    @Test func parsesBrandedFoodWithLabelServing() throws {
        let foods = try USDAFoodClient.parseSearch(Data(json.utf8))
        let yogurt = try #require(foods.first)

        #expect(yogurt.id == "usda-2345")
        #expect(yogurt.name == "Plain Nonfat Greek Yogurt")
        #expect(yogurt.brand == "Chobani")
        #expect(yogurt.barcode == "818290014153")

        let serving = try #require(yogurt.defaultServing)
        #expect(serving.label == "1 container (170 g)")
        #expect(abs(serving.facts.calories - 90.1) < 0.01)  // 53 kcal/100 g × 1.7
        #expect(abs(serving.facts.protein - 16.0) < 0.01)
        #expect(abs(serving.facts.sodiumMg - 59.5) < 0.01)
    }

    @Test func parsesSurveyFoodMeasuresAndStringNumbers() throws {
        let rice = try #require(try USDAFoodClient.parseSearch(Data(json.utf8)).dropFirst().first)
        #expect(rice.servingOptions.map(\.label).prefix(2) == ["1 cup (158 g)", "1 oz, cooked (28.4 g)"])
        #expect(abs(rice.servingOptions[0].facts.calories - 205.4) < 0.01)
        #expect(abs(rice.servingOptions[0].facts.protein - 4.266) < 0.01)
    }

    @Test func skipsFoodsWithoutCalories() throws {
        #expect(try USDAFoodClient.parseSearch(Data(json.utf8)).count == 2)
    }

    @Test func emptyResponseGivesNoFoods() throws {
        #expect(try USDAFoodClient.parseSearch(Data(#"{"totalHits":0}"#.utf8)).isEmpty)
    }
}

@MainActor
struct OpenFoodFactsParsingTests {
    @Test func parsesProductAndConvertsUnits() throws {
        let json = """
        {
          "code": "3017624010701",
          "status": 1,
          "product": {
            "code": "3017624010701",
            "product_name": "Nutella",
            "brands": "Ferrero, Nutella",
            "serving_size": "15 g",
            "serving_quantity": "15",
            "nutriments": {
              "energy-kcal_100g": 539,
              "energy-kcal_unit": "kcal",
              "proteins_100g": 6.3,
              "carbohydrates_100g": 57.5,
              "fat_100g": 30.9,
              "saturated-fat_100g": 10.6,
              "sugars_100g": 56.3,
              "salt_100g": 0.107
            }
          }
        }
        """
        let product = try #require(try OpenFoodFactsClient.parseProduct(Data(json.utf8), barcode: "3017624010701"))
        #expect(product.name == "Nutella")
        #expect(product.brand == "Ferrero")
        #expect(product.source == .openFoodFacts)

        let serving = try #require(product.defaultServing)
        #expect(serving.label == "1 serving (15 g)")
        #expect(abs(serving.facts.calories - 80.85) < 0.01)
        #expect(abs(serving.facts.sodiumMg - 6.42) < 0.01) // 0.107 g salt / 2.5 → 42.8 mg/100 g × 0.15
    }

    @Test func fallsBackToKilojoules() throws {
        let json = #"{"product":{"product_name":"Oat drink","serving_quantity":250,"serving_quantity_unit":"ml","nutriments":{"energy_100g":200}}}"#
        let product = try #require(try OpenFoodFactsClient.parseProduct(Data(json.utf8), barcode: "12345670"))
        #expect(product.defaultServing?.label == "1 serving (250 ml)")
        #expect(abs((product.servingOptions[1].facts.calories) - 47.80) < 0.01) // 100 ml option
        #expect(product.servingOptions.map(\.label).contains("1 fl oz (29.57 ml)"))
    }

    @Test func unknownOrEmptyProductsAreNil() throws {
        #expect(try OpenFoodFactsClient.parseProduct(Data(#"{"status":0,"status_verbose":"product not found"}"#.utf8), barcode: "1") == nil)
        #expect(try OpenFoodFactsClient.parseProduct(Data(#"{"product":{"product_name":"No data","nutriments":{}}}"#.utf8), barcode: "1") == nil)
    }
}

@MainActor
struct FoodSearchModelTests {
    private struct StubDatabase: FoodDatabase {
        var foods: [FoodProduct] = []
        var error: Error?
        func search(_ query: String) async throws -> [FoodProduct] {
            if let error { throw error }
            return foods
        }
        func lookup(barcode: String) async throws -> FoodProduct? { foods.first }
    }

    private let apple = FoodProduct(id: "1", name: "Apple", source: .usda,
                                    servingOptions: [ServingOption(label: "1 medium (182 g)", facts: NutritionFacts(calories: 95))])

    @Test func shortQueriesDontSearch() async {
        let model = FoodSearchModel(database: StubDatabase(foods: [apple]))
        model.query = "a"
        await model.runSearch(debounce: false)
        #expect(model.results.isEmpty)
        #expect(!model.isFailed)
    }

    @Test func searchStoresResults() async {
        let model = FoodSearchModel(database: StubDatabase(foods: [apple]))
        model.query = "apple"
        await model.runSearch(debounce: false)
        #expect(model.results == [apple])
    }

    @Test func failuresAreReported() async {
        let model = FoodSearchModel(database: StubDatabase(error: FoodDatabaseError.rateLimited))
        model.query = "apple"
        await model.runSearch(debounce: false)
        #expect(model.isFailed)
    }
}
