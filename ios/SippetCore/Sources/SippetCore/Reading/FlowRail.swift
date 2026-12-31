import Foundation

/// The steps of a recipe laid out in lanes, in the author's order (recipe rule 19): the recipe page's rail and cook
/// mode's strip both draw it. A lane carries a step's result down to the steps that take it; a step that takes nothing
/// starts in the first free lane. Where a step takes from several lanes, they end in it (Teig and Füllung meet at
/// "gießen"). A split's portions ride in their step's lane until taken. Built from `step.flow`; plain steps make one lane.
public struct FlowRail: Sendable, Equatable {
    public struct Row: Sendable, Equatable {
        public var lane: Int
        /// Its own lane brings something from above.
        public var fromAbove = false
        /// Its own lane carries its result (or a portion riding along) down.
        public var toBelow = false
        /// Other lanes running straight past.
        public var passing: [Int] = []
        /// Other lanes that bring something into this step: they curve into its node.
        public var into: [Int] = []
    }

    public private(set) var rows: [Row] = []
    public private(set) var lanes = 1
    /// Per step, the steps whose results or portions it takes, and the steps taking its own.
    public private(set) var takesFrom: [[Int]] = []
    public private(set) var takenBy: [[Int]] = []
    /// recipe rule 17: per step, the steps it waits for, and the steps waiting for it.
    public private(set) var waitsFor: [[Int]] = []
    public private(set) var waitedBy: [[Int]] = []

    public init(_ recipe: DeviceRecipe) {
        let steps = recipe.steps
        var producer: [String: Int] = [:]
        for (i, step) in steps.enumerated() {
            producer[step.key] = i
            for portion in step.result?.split ?? [] { producer[portion.key] = i }
        }
        let index = Dictionary(steps.enumerated().map { ($1.key, $0) }, uniquingKeysWith: { a, _ in a })
        takesFrom = steps.map { unique($0.takenKeys.compactMap { producer[$0] }) }
        waitsFor = steps.map { unique($0.awaitedKeys.compactMap { index[$0] }) }
        takenBy = Array(repeating: [], count: steps.count)
        waitedBy = Array(repeating: [], count: steps.count)
        for (i, sources) in takesFrom.enumerated() { for s in sources { takenBy[s].append(i) } }
        for (i, sources) in waitsFor.enumerated() { for s in sources { waitedBy[s].append(i) } }

        // Each slot holds the steps still to take what it carries.
        var slots: [Set<Int>?] = []
        for i in steps.indices {
            let incoming = slots.indices.filter { slots[$0]?.contains(i) == true }
            let lane = incoming.first ?? slots.firstIndex { $0 == nil } ?? slots.count
            if lane == slots.count { slots.append(nil) }
            let above = Set(slots.indices.filter { slots[$0] != nil })
            for s in incoming { slots[s]?.remove(i) }
            var row = Row(lane: lane, fromAbove: incoming.contains(lane))
            row.into = incoming.filter { $0 != lane }
            for s in row.into where slots[s]?.isEmpty == true { slots[s] = nil }
            let carried = (slots[lane] ?? []).union(takenBy[i])
            slots[lane] = carried.isEmpty ? nil : carried
            row.toBelow = slots[lane] != nil
            row.passing = slots.indices.filter { $0 != lane && slots[$0] != nil && above.contains($0) }.sorted()
            while slots.last == .some(nil) { slots.removeLast() }
            lanes = max(lanes, slots.count, lane + 1)
            rows.append(row)
        }
    }

    /// Lanes running down from row `i` to the next row.
    public func below(_ i: Int) -> [Int] {
        guard rows.indices.contains(i) else { return [] }
        let row = rows[i]
        return (row.passing + (row.toBelow ? [row.lane] : [])).sorted()
    }

    /// Cook mode's reminders at step `i` (cooking 5): the steps done before it that a step after it waits for,
    /// from the step after them until the step that waits ("Ofen vorheizen" while the filling is mixed).
    public func reminders(at i: Int) -> [Int] {
        waitedBy.indices.filter { s in s < i && waitedBy[s].contains { $0 > i } }
    }

    /// The other parts step `i` brings together, for a single rail that can't show lanes meeting: the steps it takes
    /// from besides the one right before it.
    public func joins(_ i: Int) -> [Int] {
        takesFrom[i].filter { $0 != i - 1 }.sorted()
    }

    /// The part a step belongs to, for "joins Teig": its section, else its result's name; nil leaves it to the reader.
    public func partName(_ i: Int, in recipe: DeviceRecipe) -> String? {
        let step = recipe.steps[i]
        return recipe.sectionName(step.section) ?? step.result?.name
    }
}

private func unique(_ values: [Int]) -> [Int] {
    var seen = Set<Int>()
    return values.filter { seen.insert($0).inserted }
}

// MARK: what a step takes

/// A result or portion a step takes from earlier steps: "500 g Boden".
public struct TakenPart: Sendable, Hashable {
    public var name: String
    public var amount: Amount?

    public init(name: String, amount: Amount? = nil) {
        self.name = name
        self.amount = amount
    }
}

/// What a step takes from earlier steps, with amounts: "500 g Boden", "Masse". In a chain, a result without a name is
/// just "what you made before", so it isn't listed. Where several things come together (a merge), each is named: an
/// unnamed result by what its step took ("Boden"), else by the step's label.
public func takenParts(_ step: Step, in recipe: DeviceRecipe) -> [TakenPart] {
    let keys = step.takenKeys
    return keys.compactMap { key in
        if let other = recipe.step(key) {
            if let name = other.result?.name { return TakenPart(name: name, amount: other.result?.amount) }
            return keys.count > 1 ? TakenPart(name: carriedName(other, in: recipe) ?? other.label) : nil
        }
        return recipe.portion(key).map { TakenPart(name: $0.name, amount: $0.amount) }
    }
}

/// The name an unnamed result carries on from what its step took: `boden` takes the portion "Boden".
private func carriedName(_ step: Step, in recipe: DeviceRecipe, depth: Int = 0) -> String? {
    if let name = step.result?.name { return name }
    guard depth < 8 else { return nil }
    for key in step.takenKeys {
        if let other = recipe.step(key), let name = carriedName(other, in: recipe, depth: depth + 1) { return name }
        if let portion = recipe.portion(key) { return portion.name }
    }
    return nil
}

// MARK: ingredients by step

/// Ingredients a reader shows together: with a flow, the ones the same step uses (`step` is its index); else all of
/// a section's ingredients, as written.
public struct IngredientRun: Sendable, Hashable {
    public var step: Int?
    public var ingredients: [Ingredient]
}

/// A section's ingredients (cooking 3); `section` is nil for those without one.
public struct IngredientGroup: Sendable, Hashable {
    public var section: RecipeSection?
    public var runs: [IngredientRun]
}

/// Loose ingredients first, then each section in order. `byStep`: within a section, by the first step that uses them
/// (stable: then as written), in runs per step; ingredients no step uses come last.
public func ingredientGroups(_ recipe: DeviceRecipe, byStep: Bool) -> [IngredientGroup] {
    let firstUse = Dictionary(
        recipe.steps.enumerated().flatMap { i, step in (step.uses ?? []).map { ($0, i) } },
        uniquingKeysWith: { a, _ in a })
    func runs(_ items: [Ingredient]) -> [IngredientRun] {
        guard byStep else { return [IngredientRun(step: nil, ingredients: items)] }
        let ordered = items.enumerated()
            .sorted { (firstUse[$0.element.key] ?? .max, $0.offset) < (firstUse[$1.element.key] ?? .max, $1.offset) }
            .map(\.element)
        var runs: [IngredientRun] = []
        for ingredient in ordered {
            let step = firstUse[ingredient.key]
            if runs.last?.step == step, !runs.isEmpty {
                runs[runs.count - 1].ingredients.append(ingredient)
            } else {
                runs.append(IngredientRun(step: step, ingredients: [ingredient]))
            }
        }
        return runs
    }
    var groups: [IngredientGroup] = []
    let loose = recipe.ingredients.filter { $0.section == nil }
    if !loose.isEmpty { groups.append(IngredientGroup(section: nil, runs: runs(loose))) }
    for section in recipe.sections {
        let items = recipe.ingredients.filter { $0.section == section.key }
        if !items.isEmpty { groups.append(IngredientGroup(section: section, runs: runs(items))) }
    }
    return groups
}
