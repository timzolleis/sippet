import SippetCore
import SwiftUI

/// A cookbook page: title, quiet facts, Zutaten and Zubereitung in one scroll, with the flow woven in: ingredients by the
/// step that takes them, steps on a rail that shows parallel parts and where they meet.
/// Turned to landscape (or an iPad in landscape), a recipe whose table fits readably shows the table instead, the whole
/// width at once (cooking 1); turning back returns to the page where it was. No switch: the orientation is the mode.
/// Wide without a table: Zutaten left, Zubereitung right, each scrolling on its own.
struct RecipeScreen: View {
    let recipe: DeviceRecipe
    @AppStorage(MeasurementSystem.defaultsKey) private var defaultUnits = MeasurementSystem.asWritten
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var yield: Double
    @State private var unitsOverride: MeasurementSystem?
    @State private var checked: Set<String> = []
    @State private var shopped: Set<String> = []
    @State private var cookAt: CookStart?
    @State private var showShopping = false
    @State private var titleInBar = false
    /// The table's tapped step, shown in a popover at its cell.
    @State private var tableStep: String?
    @State private var showsTable = false
    /// The page's place, kept while the table is shown. Written on every scroll frame, so not observed.
    @State private var pagePosition = ScrollPosition()
    @State private var pageOffset = Unobserved<CGFloat>(0)
    @State private var readings = Memo<RecipeReading.Inputs, RecipeReading>()
    @State private var tables = Memo<TableInputs, TableLayoutPlan?>()
    @Namespace private var transitions

    init(recipe: DeviceRecipe, yield: Double? = nil) {
        self.recipe = recipe
        _yield = State(initialValue: yield ?? recipe.yield.amount.value)
    }

    /// Cook mode opens at a step and zooms out of the button that opened it.
    struct CookStart: Identifiable {
        let step: Int
        var id: Int { step }
    }

    private struct TableInputs: Equatable {
        let reading: RecipeReading.Inputs
        let width: CGFloat
        let typeSize: DynamicTypeSize
    }

    private var units: MeasurementSystem { unitsOverride ?? defaultUnits }

    private var inputs: RecipeReading.Inputs {
        RecipeReading.Inputs(id: recipe.id, revision: recipe.revision, yield: yield, units: units)
    }

    /// The table's side margin.
    private static let tableMargin: CGFloat = 20
    private static let sheetRadius: CGFloat = 28
    private static let wideWidth: CGFloat = 560

    var body: some View {
        let inputs = inputs
        let reading = readings(inputs) { RecipeReading(recipe, yield: $0.yield, units: $0.units) }
        GeometryReader { geo in
            let landscape = (geo.size.width > geo.size.height || DebugScroll.forceTable) && geo.size.width >= Self.wideWidth
            if landscape, let plan = tablePlan(reading, inputs: inputs, width: geo.size.width - 2 * Self.tableMargin) {
                overview(reading, plan: plan)
            } else if geo.size.width >= Self.wideWidth {
                wide(reading, size: geo.size)
            } else {
                narrow(reading, size: geo.size)
            }
        }
        .fontDesign(.rounded)
        // The bar shows the title once the page's own title has scrolled under it.
        .navigationTitle(titleInBar && !showsTable ? recipe.title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Shopping", systemImage: "basket") { showShopping = true }
            }
            .matchedTransitionSource(id: "shopping", in: transitions)
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                Button("Cook") { cookAt = CookStart(step: 0) }
                    .fontWeight(.semibold)
                    .buttonStyle(.glassProminent)
                    .disabled(recipe.steps.isEmpty)
            }
            .matchedTransitionSource(id: "cook", in: transitions)
        }
        .fullScreenCover(item: $cookAt) { start in
            CookModeScreen(reading: reading, checked: $checked, startAt: start.step)
                .navigationTransition(.zoom(sourceID: "cook", in: transitions))
        }
        .sheet(isPresented: $showShopping) {
            IngredientSheet(title: "Shopping", sections: IngredientSectionData.shopping(reading.recipe, units: units), checked: $shopped)
                .navigationTransition(.zoom(sourceID: "shopping", in: transitions))
        }
        #if DEBUG
        .task {
            if LaunchArguments.has("-SippetShopping") { showShopping = true }
            if let ticks = UserDefaults.standard.string(forKey: "SippetTick") { checked = Set(ticks.split(separator: ",").map(String.init)) }
            if let step = UserDefaults.standard.string(forKey: "SippetSelectStep") {
                try? await Task.sleep(for: .seconds(1))
                tableStep = step
            }
        }
        #endif
    }

    private func tablePlan(_ reading: RecipeReading, inputs: RecipeReading.Inputs, width: CGFloat) -> TableLayoutPlan? {
        tables(TableInputs(reading: inputs, width: width, typeSize: typeSize)) {
            TableLayoutPlan(reading: reading, width: $0.width, typeSize: $0.typeSize)
        }
    }

    // MARK: layouts

    /// The art's height: the header's aspect, at most 40 % of the screen (landscape).
    private func heroHeight(width: CGFloat, screen: CGSize) -> CGFloat {
        min(width / ArtGeometry.heroAspect, screen.height * 0.4)
    }

    /// One scroll: art, header, Zutaten, Zubereitung. Its place survives a turn to the table and back.
    private func narrow(_ reading: RecipeReading, size: CGSize) -> some View {
        let hero = heroHeight(width: size.width, screen: size)
        return ScrollView {
            VStack(spacing: 0) {
                HeroArt(id: recipe.id, height: hero)
                VStack(alignment: .leading, spacing: 40) {
                    header(reading, wide: false)
                    ingredients(reading)
                    steps(reading).id("steps")
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 56)
                .frame(maxWidth: 620, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .pageSheet(radius: Self.sheetRadius)
            }
        }
        .scrollPosition($pagePosition)
        .ignoresSafeArea(.container, edges: .top)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
            pageOffset.value = y
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > hero + 40 } action: {
            titleInBar = $1
        }
        .onAppear {
            if pageOffset.value > 0 { pagePosition.scrollTo(y: pageOffset.value) }
        }
        #if DEBUG
        .defaultScrollAnchor(DebugScroll.anchor)
        .task {
            if LaunchArguments.has("-SippetScrollSteps") {
                try? await Task.sleep(for: .seconds(1))
                pagePosition.scrollTo(id: "steps", anchor: .top)
            }
            if let y = UserDefaults.standard.string(forKey: "SippetScrollY").flatMap(Double.init) {
                try? await Task.sleep(for: .seconds(1))
                pagePosition.scrollTo(y: y)
            }
        }
        #endif
    }

    private func wide(_ reading: RecipeReading, size: CGSize) -> some View {
        let column = min(max(size.width * 0.42, 250), 440)
        let hero = heroHeight(width: column, screen: size)
        return HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    HeroArt(id: recipe.id, height: hero)
                    VStack(alignment: .leading, spacing: 36) {
                        header(reading, wide: true)
                        ingredients(reading)
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 28)
                    .padding(.bottom, 48)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pageSheet(radius: Self.sheetRadius)
                }
            }
            .ignoresSafeArea(.container, edges: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > hero + 40 } action: { titleInBar = $1 }
            .frame(width: column)
            Rectangle().fill(.separator).frame(width: 0.5).ignoresSafeArea(edges: .bottom)
            ScrollView {
                steps(reading)
                    .padding(.horizontal, 36)
                    .padding(.top, 4)
                    .padding(.bottom, 48)
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// The table, as in the picture: "Veganer Russischer Zupfkuchen (Springform 26 cm, 12 Stück)", then the grid.
    private func overview(_ reading: RecipeReading, plan: TableLayoutPlan) -> some View {
        let facts = [recipe.vesselName, reading.yieldText].compactMap { $0 }.joined(separator: ", ")
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(Text(recipe.title).fontWeight(.bold)) \(Text("(\(facts))").foregroundStyle(.secondary))")
                    .font(.rounded(.title3, weight: .regular))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                RecipeTableScreen(reading: reading, layout: plan, selected: $tableStep, cook: cook(from:))
            }
            .padding(.horizontal, Self.tableMargin)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .onAppear { showsTable = true }
        .onDisappear {
            showsTable = false
            tableStep = nil
        }
    }

    /// "Cook from here" in the table's popover: the popover goes first, then cook mode comes up.
    private func cook(from index: Int) {
        tableStep = nil
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            cookAt = CookStart(step: index)
        }
    }

    // MARK: sections

    private func header(_ reading: RecipeReading, wide: Bool) -> some View {
        RecipeHeader(recipe: recipe, yieldText: reading.yieldText, wide: wide, yield: $yield, units: Binding(
            get: { units }, set: { unitsOverride = $0 }))
    }

    private func ingredients(_ reading: RecipeReading) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeading(title: "Ingredients", systemName: "carrot.fill")
            IngredientList(sections: reading.ingredients, checked: $checked)
        }
    }

    private func steps(_ reading: RecipeReading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: "Preparation", systemName: "frying.pan.fill")
                .padding(.bottom, 22)
            FlowSteps(reading: reading) { cookAt = CookStart(step: $0) }
        }
    }
}

private extension View {
    /// The page's body as a sheet over the art: rounded top, pulled up over the art's lower edge.
    func pageSheet(radius: CGFloat) -> some View {
        background(Color(.systemBackground), in: .rect(topLeadingRadius: radius, topTrailingRadius: radius))
            .padding(.top, -radius)
    }
}

/// The recipe's art, full bleed under the toolbar; pulled down, it stretches instead of showing a gap.
private struct HeroArt: View {
    let id: String
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            let pull = max(0, geo.frame(in: .scrollView).minY)
            // Scaled, not re-laid out: the art is an image rendered once for this size.
            RecipeArtView(id: id)
                .frame(width: geo.size.width, height: height)
                .scaleEffect(1 + pull / height, anchor: .bottom)
        }
        .frame(height: height)
    }
}
