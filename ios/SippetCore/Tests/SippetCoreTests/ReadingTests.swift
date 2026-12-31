import Foundation
import Testing
@testable import SippetCore

// specs/ios.md Screens: the rail, cook mode's reminders, what a step takes, ingredients by step. The Zupfkuchen from
// the golden file: Teig (steps 2–4) and Füllung (5–7) run side by side and meet at "gießen" (8).

private struct Recipes: Decodable { var recipes: [String: DeviceRecipe] }

private let golden: [String: DeviceRecipe] = {
    let data = try! Data(contentsOf: goldenFile("cooking.json"))
    return try! SippetJSON.decoder().decode(Recipes.self, from: data).recipes
}()

private let zupfkuchen = golden["zupfkuchen"]!
private func index(_ key: String) -> Int { zupfkuchen.steps.firstIndex { $0.key == key }! }

@Test func teigAndFuellungRunInTwoLanesAndMeetAtGiessen() {
    let rail = FlowRail(zupfkuchen)
    #expect(rail.lanes == 2)
    #expect(rail.rows[index("verkneten")].lane == 0)
    #expect(rail.rows[index("verruehren")].lane == 1)
    let giessen = rail.rows[index("giessen")]
    #expect(giessen.lane == 0)
    #expect(giessen.into == [1])
    #expect(giessen.fromAbove)
}

@Test func theZupfteigRidesPastTheFillingInTheTeigLane() {
    let rail = FlowRail(zupfkuchen)
    #expect(rail.rows[index("verruehren")].passing == [0])
    #expect(rail.below(index("untermixen")) == [0, 1])
}

@Test func waitingStepsKnowBothEnds() {
    let rail = FlowRail(zupfkuchen)
    #expect(rail.waitsFor[index("backen")] == [index("vorheizen")])
    #expect(rail.waitedBy[index("vorheizen")] == [index("backen")])
}

@Test func theOvenIsRemindedFromTheStepAfterPreheatingUntilBaking() {
    let rail = FlowRail(zupfkuchen)
    let vorheizen = index("vorheizen")
    #expect(!rail.reminders(at: vorheizen).contains(vorheizen))
    #expect(rail.reminders(at: index("verruehren")).contains(vorheizen))
    #expect(rail.reminders(at: index("giessen")).contains(vorheizen))
    #expect(!rail.reminders(at: index("backen")).contains(vorheizen))
}

@Test func giessenJoinsTheTeigPartsToTheFillingRightBeforeIt() {
    let rail = FlowRail(zupfkuchen)
    #expect(rail.joins(index("giessen")) == [index("verkneten"), index("boden")])
    #expect(rail.partName(index("untermixen"), in: zupfkuchen) == "Füllung")
}

@Test func plainStepsMakeOneLane() {
    let rail = FlowRail(golden["pasta"]!)
    #expect(rail.lanes == 1)
    #expect(rail.rows.allSatisfy { $0.lane == 0 && $0.into.isEmpty })
}

@Test func aMergeNamesEveryPartAndAnUnnamedResultByWhatItCarries() {
    let parts = takenParts(zupfkuchen.step("giessen")!, in: zupfkuchen)
    #expect(parts.map(\.name) == ["Boden", "Füllung", "Zupfteig"])
    #expect(parts.last?.amount?.value == 250)
}

@Test func aChainLeavesAnUnnamedResultOut() {
    #expect(takenParts(zupfkuchen.step("backen")!, in: zupfkuchen).isEmpty)
    #expect(takenParts(zupfkuchen.step("untermixen")!, in: zupfkuchen).map(\.name) == ["Masse"])
}

@Test func ingredientsComeInRunsByTheStepThatUsesThem() {
    let teig = ingredientGroups(zupfkuchen, byStep: true).first { $0.section?.key == "teig" }!
    #expect(teig.runs.map(\.step) == [index("mischen"), index("verkneten")])
    #expect(teig.runs[1].ingredients.map(\.key) == ["butter-teig"])
}

@Test func withoutStepsASectionIsOneRunAsWritten() {
    let groups = ingredientGroups(zupfkuchen, byStep: false)
    #expect(groups.map { $0.section?.name } == ["Teig", "Füllung"])
    #expect(groups.allSatisfy { $0.runs.count == 1 && $0.runs[0].step == nil })
    #expect(groups.flatMap { $0.runs.flatMap(\.ingredients) }.count == zupfkuchen.ingredients.count)
}

@Test func lookupsResolveTheRecipesKeys() {
    #expect(zupfkuchen.sectionName("fuellung") == "Füllung")
    #expect(zupfkuchen.sectionName(nil) == nil)
    #expect(zupfkuchen.portion("zupfteig")?.name == "Zupfteig")
    #expect(zupfkuchen.vesselName == zupfkuchen.equipment.first { $0.key == zupfkuchen.yield.vessel }?.name)
    #expect(Step(key: "b", label: "backen").text == "backen")
    #expect(Step(key: "b", label: "backen", sentence: "60 Minuten backen.").text == "60 Minuten backen.")
}
