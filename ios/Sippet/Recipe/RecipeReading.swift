import SippetCore
import SwiftUI

/// A recipe as the cook reads it now: scaled to their yield, in their units, its flow laid out, its ingredients
/// grouped (cooking 3, 6, 8). The page, the table, and cook mode all read this one value. A screen builds it through a
/// `Memo`, so scrolling, checking an ingredient, or a popover don't scale the recipe or lay out the rail again.
struct RecipeReading {
    /// What a reading derives from. A recipe's content changes only with its revision.
    struct Inputs: Equatable {
        let id: String
        let revision: Int
        let yield: Double
        let units: MeasurementSystem
    }

    /// Scaled to the cook's yield.
    let recipe: DeviceRecipe
    let units: MeasurementSystem
    let rail: FlowRail
    /// Zutaten as the page shows them: with a flow, in runs by the step that uses them.
    let ingredients: [IngredientSectionData]

    init(_ original: DeviceRecipe, yield: Double, units: MeasurementSystem) {
        recipe = scaleRecipe(original, toYield: yield)
        self.units = units
        rail = FlowRail(recipe)
        ingredients = IngredientSectionData.of(recipe, units: units, byStep: recipe.hasFlow)
    }

    var steps: [Step] { recipe.steps }

    func amount(_ amount: Amount) -> String { Format.amount(amount, system: units) }

    /// "12 Stück": the cook's yield in the recipe's unit.
    var yieldText: String {
        amountText(Amount(value: recipe.yield.amount.value, unit: recipe.yield.amount.unit), language: Format.language)
    }

    /// A step's index by key.
    func index(of key: String) -> Int? { steps.firstIndex { $0.key == key } }

    func facts(_ step: Step, duration: Bool = true) -> [Fact] {
        Fact.of(step, in: recipe, units: units, duration: duration)
    }

    func takenParts(_ step: Step) -> [TakenPart] { SippetCore.takenParts(step, in: recipe) }

    /// Ingredients the step uses and parts it takes, as cook mode lists them: "200 g vegane Butter", "250 g Zupfteig".
    func inputs(_ step: Step) -> (used: [Ingredient], taken: [TakenPart]) {
        (recipe.ingredients(usedBy: step), takenParts(step))
    }
}
