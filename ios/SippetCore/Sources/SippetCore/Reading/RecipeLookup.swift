import Foundation

// A recipe refers to its parts by key: a step's section, equipment, uses and takes, the yield's vessel.
// These resolve the keys, so callers say what they mean instead of searching the arrays.

extension DeviceRecipe {
    public func step(_ key: String) -> Step? { steps.first { $0.key == key } }

    public func ingredient(_ key: String) -> Ingredient? { ingredients.first { $0.key == key } }

    /// A portion of a split result (recipe rule 5), by its key.
    public func portion(_ key: String) -> Portion? {
        steps.lazy.compactMap { $0.result?.split?.first { $0.key == key } }.first
    }

    /// "Füllung" for `fuellung`; nil for no section or an unknown key.
    public func sectionName(_ key: String?) -> String? {
        guard let key else { return nil }
        return sections.first { $0.key == key }?.name
    }

    /// The equipment's name, or the key when the recipe doesn't list it.
    public func equipmentName(_ key: String) -> String {
        equipment.first { $0.key == key }?.name ?? key
    }

    /// "Springform 26 cm": what the yield is made in.
    public var vesselName: String? { yield.vessel.map(equipmentName) }

    /// The ingredients a step uses, in the step's order.
    public func ingredients(usedBy step: Step) -> [Ingredient] {
        (step.uses ?? []).compactMap(ingredient)
    }
}

extension Step {
    /// What a cook reads: the sentence, else the label. Never the generated "label (A, B)" of `stepSentence`:
    /// readers show the ingredients next to it.
    public var text: String { sentence ?? label }

    /// The keys of the results and portions this step takes: the derived flow, else what the author wrote.
    public var takenKeys: [String] { flow?.takes ?? takes ?? [] }

    /// The keys of the steps this one waits for (recipe rule 17).
    public var awaitedKeys: [String] { flow?.waitsFor ?? waitsFor ?? [] }
}
