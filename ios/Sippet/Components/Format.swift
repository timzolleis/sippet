import SippetCore
import SwiftUI

/// Text for amounts, times, and temperatures in the device language. No cooking logic: that lives in SippetCore.
enum Format {
    static var language: Language { AppConfig.language }

    static func minutes(_ value: Double) -> String {
        let total = Int(value.rounded())
        let hours = total / 60, rest = total % 60
        let de = language == .de
        switch (hours, rest) {
        case (0, _): return de ? "\(rest) Min." : "\(rest) min"
        case (_, 0): return de ? "\(hours) Std." : "\(hours) h"
        default: return de ? "\(hours) Std. \(rest) Min." : "\(hours) h \(rest) min"
        }
    }

    static func duration(_ d: StepDuration) -> String { durationText(d, language: language) }

    static func temperature(_ t: Temperature, system: MeasurementSystem) -> String {
        let shown = temperatureInMeasurementSystem(t, system: system)
        let unit = shown.scale == .celsius ? "°C" : "°F"
        let number = { (v: Double) in v.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: language.rawValue))) }
        var text = shown.maxDegrees.map { "\(number(shown.degrees))–\(number($0)) \(unit)" } ?? "\(number(shown.degrees)) \(unit)"
        if let mode = t.mode { text += " " + heatingModeLabel(mode, language: language) }
        return text
    }

    static func amount(_ amount: Amount, system: MeasurementSystem) -> String {
        amountText(amountInMeasurementSystem(amount, system: system), language: language)
    }

    /// ", auspressen (unbehandelt), optional": what follows the item.
    static func ingredientDetail(_ ingredient: Ingredient) -> String {
        var detail = ""
        if let prep = ingredient.prep, !prep.isEmpty { detail += ", " + prep }
        if let note = ingredient.note, !note.isEmpty { detail += " (" + note + ")" }
        if ingredient.optional == true { detail += ", " + String(localized: "optional") }
        return detail
    }

    /// "30 g Zitronensaft, auspressen": the whole line, for VoiceOver.
    static func ingredientLine(_ ingredient: Ingredient, system: MeasurementSystem) -> String {
        let amount = ingredient.amount.map { self.amount($0, system: system) + " " } ?? ""
        return amount + ingredient.item + ingredientDetail(ingredient)
    }

    /// "500 g Boden": a part a step takes, as it reads in a sentence.
    static func taken(_ part: TakenPart, system: MeasurementSystem) -> String {
        part.amount.map { "\(amount($0, system: system)) \(part.name)" } ?? part.name
    }
}

extension MeasurementSystem {
    var title: LocalizedStringKey {
        switch self {
        case .asWritten: "As written"
        case .metric: "Metric"
        case .us: "US"
        }
    }
}
