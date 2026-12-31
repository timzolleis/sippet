import SwiftUI

/// Remembers the last output for an input: derived data a body needs on every evaluation (a scaled recipe, a table's
/// fit) is computed once per change of what it derives from. Not observed, so reading or filling it never invalidates
/// a view; keep one in `@State` so it lives as long as the view.
final class Memo<Input: Equatable, Output> {
    private var last: (input: Input, output: Output)?

    func callAsFunction(_ input: Input, _ make: (Input) -> Output) -> Output {
        if let last, last.input == input { return last.output }
        let output = make(input)
        last = (input, output)
        return output
    }
}

/// A value a view writes often and reads rarely (a scroll offset to restore later): writing it doesn't re-render.
final class Unobserved<Value> {
    var value: Value
    init(_ value: Value) { self.value = value }
}

extension Binding where Value: OptionalValue {
    /// `true` while the optional holds a value; setting `false` clears it. For alerts, dialogs, and popovers that
    /// present an optional.
    var isPresent: Binding<Bool> {
        Binding<Bool>(get: { !wrappedValue.isNone }, set: { if !$0 { wrappedValue = .none } })
    }
}

protocol OptionalValue {
    var isNone: Bool { get }
    static var none: Self { get }
}

extension Optional: OptionalValue {
    var isNone: Bool { self == nil }
}
