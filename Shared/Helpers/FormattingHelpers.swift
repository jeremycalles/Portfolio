import Foundation

// MARK: - Currency & Quantity Formatting

func formatCurrency(_ value: Double, currency: String) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .currency
    formatter.currencyCode = currency
    formatter.maximumFractionDigits = 2
    return formatter.string(from: NSNumber(value: value)) ?? "\(currency) \(value)"
}

/// Uses the same locale as currency amounts, so "378,54" sits next to "44 421,67 €"
/// instead of mixing decimal separators on one screen.
func formatQuantity(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    #if os(iOS)
    // Up to 4 decimals, trailing zeros trimmed ("378,54", not "378,5400").
    return value.formatted(.number.precision(.fractionLength(0...4)).grouping(.never).locale(locale))
    #else
    let digits: Int
    if value == floor(value) {
        digits = 0
    } else if value * 10 == floor(value * 10) {
        digits = 1
    } else {
        digits = 4
    }
    return value.formatted(.number.precision(.fractionLength(digits)).grouping(.never).locale(locale))
    #endif
}

/// Compact amount for axes and ring centers ("13,2 k", "1,2 M").
/// Three significant digits so neighbouring axis ticks stay distinct
/// (the old "%.0fK" printed 13K for 12 500, 13 000 and 13 500).
func formatCompactCurrency(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    value.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)).locale(locale))
}

/// Signed, locale-aware percent from a value in percent units (1.24 → "+1,24 %" in French).
func formatPercentChange(_ percent: Double, fractionDigits: Int = 2, locale: Locale = .autoupdatingCurrent) -> String {
    (percent / 100).formatted(
        .percent
            .precision(.fractionLength(fractionDigits))
            .sign(strategy: .always(includingZero: false))
            .locale(locale)
    )
}

/// Unsigned, locale-aware percent from a value in percent units.
func formatPercent(_ percent: Double, fractionDigits: Int = 2, locale: Locale = .autoupdatingCurrent) -> String {
    (percent / 100).formatted(.percent.precision(.fractionLength(fractionDigits)).locale(locale))
}

// MARK: - Decimal Parsing

/// Converts `value` to EUR. Returns `value` when the currency is EUR or missing.
/// Returns `nil` when a non-EUR currency has no exchange rate — never treat the raw amount as EUR.
enum CurrencyConversion {
    static func euros(value: Double, fromCurrency: String?, rate: Double?) -> Double? {
        guard let currency = fromCurrency?.trimmingCharacters(in: .whitespacesAndNewlines),
              !currency.isEmpty,
              currency.uppercased() != "EUR" else {
            return value
        }
        guard let rate else { return nil }
        return value * rate
    }

    /// Converts between two currencies through EUR. Rates are per one EUR-quoted unit of
    /// each currency. A missing currency means the value is already in the target currency.
    static func converted(value: Double, from: String?, to: String?, fromRate: Double?, toRate: Double?) -> Double? {
        guard needsConversion(from: from, to: to) else { return value }
        guard let euros = euros(value: value, fromCurrency: from, rate: fromRate) else { return nil }
        if normalizedCode(to) == "EUR" { return euros }
        guard let toRate, toRate > 0 else { return nil }
        return euros / toRate
    }

    static func needsConversion(from: String?, to: String?) -> Bool {
        guard let from = normalizedCode(from), let to = normalizedCode(to) else { return false }
        return from != to
    }

    private static func normalizedCode(_ currency: String?) -> String? {
        guard let code = currency?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              !code.isEmpty else { return nil }
        return code
    }
}

/// Locale-aware decimal parsing (handles comma or period as decimal separator).
/// Tries current locale first, then fallback replacing comma with period.
func parseDecimal(_ text: String) -> Double? {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.locale = .current
    if let number = formatter.number(from: text) {
        return number.doubleValue
    }
    return Double(text.replacingOccurrences(of: ",", with: "."))
}
