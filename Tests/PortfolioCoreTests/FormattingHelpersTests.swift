import Testing
import Foundation
@testable import PortfolioMultiplatform

@Suite("FormattingHelpers")
struct FormattingHelpersTests {

    // MARK: - formatQuantity

    private let en = Locale(identifier: "en_US")

    @Test("formatQuantity formats whole numbers without decimals")
    func formatQuantityWholeNumber() {
        #expect(formatQuantity(10.0, locale: en) == "10")
        #expect(formatQuantity(0.0, locale: en) == "0")
        #expect(formatQuantity(1000.0, locale: en) == "1000")
    }

    @Test("formatQuantity formats one-decimal values with 1 digit")
    func formatQuantityOneDecimal() {
        #expect(formatQuantity(10.5, locale: en) == "10.5")
        #expect(formatQuantity(0.3, locale: en) == "0.3")
    }

    @Test("formatQuantity shows up to 4 decimals without trailing zeros")
    func formatQuantityMultiDecimal() {
        #expect(formatQuantity(10.25, locale: en) == "10.25")
        #expect(formatQuantity(2.123456, locale: en) == "2.1235")
        #expect(formatQuantity(0.1234, locale: en) == "0.1234")
        #expect(formatQuantity(1.0001, locale: en) == "1.0001")
    }

    @Test("formatQuantity uses the locale's decimal separator and no grouping")
    func formatQuantityFrench() {
        let fr = Locale(identifier: "fr_FR")
        #expect(formatQuantity(378.54, locale: fr) == "378,54")
        #expect(formatQuantity(1234.5, locale: fr) == "1234,5")
    }

    // MARK: - formatCompactCurrency

    private let us = Locale(identifier: "en_US")
    private let fr = Locale(identifier: "fr_FR")

    @Test("formatCompactCurrency formats millions with M suffix")
    func formatCompactMillions() {
        #expect(formatCompactCurrency(1_000_000, locale: us) == "1M")
        #expect(formatCompactCurrency(2_500_000, locale: us) == "2.5M")
    }

    @Test("formatCompactCurrency formats thousands with K suffix")
    func formatCompactThousands() {
        #expect(formatCompactCurrency(1_000, locale: us) == "1K")
        #expect(formatCompactCurrency(50_000, locale: us) == "50K")
        #expect(formatCompactCurrency(999_999, locale: us) == "1M")
    }

    @Test("formatCompactCurrency keeps neighbouring axis ticks distinct")
    func formatCompactAxisTicks() {
        let ticks = [12_500.0, 13_000, 13_500].map { formatCompactCurrency($0, locale: us) }
        #expect(ticks == ["12.5K", "13K", "13.5K"])
    }

    @Test("formatCompactCurrency formats small values without suffix")
    func formatCompactSmall() {
        #expect(formatCompactCurrency(999, locale: us) == "999")
        #expect(formatCompactCurrency(0, locale: us) == "0")
        #expect(formatCompactCurrency(42, locale: us) == "42")
    }

    // MARK: - formatPercentChange

    @Test("formatPercentChange always shows the sign")
    func formatPercentChangeSign() {
        #expect(formatPercentChange(1.24, locale: us) == "+1.24%")
        #expect(formatPercentChange(-3.5, fractionDigits: 1, locale: us) == "-3.5%")
    }

    @Test("formatPercentChange follows the locale's decimal separator")
    func formatPercentChangeFrench() {
        let text = formatPercentChange(1.24, locale: fr)
        #expect(text.hasPrefix("+1,24"))
        #expect(text.hasSuffix("%"))
    }

    // MARK: - parseDecimal

    @Test("parseDecimal parses standard decimal with period")
    func parseDecimalPeriod() {
        let result = parseDecimal("123.45")
        #expect(result != nil)
        #expect(abs(result! - 123.45) < 0.001)
    }

    @Test("parseDecimal parses comma as decimal separator")
    func parseDecimalComma() {
        let result = parseDecimal("123,45")
        #expect(result != nil)
        #expect(abs(result! - 123.45) < 0.001)
    }

    @Test("parseDecimal returns nil for invalid input")
    func parseDecimalInvalid() {
        #expect(parseDecimal("abc") == nil)
        #expect(parseDecimal("") == nil)
    }

    @Test("parseDecimal parses integer strings")
    func parseDecimalInteger() {
        let result = parseDecimal("42")
        #expect(result != nil)
        #expect(result! == 42.0)
    }

    // MARK: - formatCurrency

    @Test("formatCurrency produces a non-empty string")
    func formatCurrencyBasic() {
        let result = formatCurrency(1234.56, currency: "EUR")
        #expect(!result.isEmpty)
    }

    @Test("formatCurrency contains the value digits")
    func formatCurrencyContainsValue() {
        let result = formatCurrency(1234.56, currency: "USD")
        #expect(result.contains("1") && result.contains("234"))
    }

    @Test("formatCurrency handles zero")
    func formatCurrencyZero() {
        let result = formatCurrency(0, currency: "EUR")
        #expect(result.contains("0"))
    }

    @Test("formatCurrency handles negative values")
    func formatCurrencyNegative() {
        let result = formatCurrency(-500.0, currency: "EUR")
        #expect(result.contains("500"))
    }

    // MARK: - CurrencyConversion

    @Test("A USD price on an EUR instrument converts to EUR")
    func convertsForeignPriceToInstrumentCurrency() {
        let value = CurrencyConversion.converted(value: 100, from: "USD", to: "EUR", fromRate: 0.9, toRate: 1)
        #expect(value == 90)
    }

    @Test("An EUR price on a USD instrument converts to USD")
    func convertsEuroPriceToForeignInstrumentCurrency() {
        let value = CurrencyConversion.converted(value: 90, from: "EUR", to: "USD", fromRate: 1, toRate: 0.9)
        #expect(value == 100)
    }

    @Test("Matching or unknown currencies keep the value")
    func keepsValueWithoutCurrencyMismatch() {
        #expect(CurrencyConversion.converted(value: 10, from: " usd ", to: "USD", fromRate: nil, toRate: nil) == 10)
        #expect(CurrencyConversion.converted(value: 10, from: nil, to: "USD", fromRate: nil, toRate: nil) == 10)
        #expect(CurrencyConversion.converted(value: 10, from: "USD", to: nil, fromRate: nil, toRate: nil) == 10)
    }

    @Test("A missing rate never passes the raw amount through")
    func missingRateReturnsNil() {
        #expect(CurrencyConversion.converted(value: 10, from: "USD", to: "EUR", fromRate: nil, toRate: 1) == nil)
        #expect(CurrencyConversion.converted(value: 10, from: "EUR", to: "USD", fromRate: 1, toRate: nil) == nil)
        #expect(CurrencyConversion.converted(value: 10, from: "EUR", to: "USD", fromRate: 1, toRate: 0) == nil)
    }

    @Test("euros returns the raw value for EUR or missing currency")
    func eurosPassthroughForEUR() {
        #expect(CurrencyConversion.euros(value: 10, fromCurrency: "EUR", rate: nil) == 10)
        #expect(CurrencyConversion.euros(value: 10, fromCurrency: nil, rate: nil) == 10)
        #expect(CurrencyConversion.euros(value: 10, fromCurrency: "  ", rate: nil) == 10)
    }

    @Test("euros applies the rate for a non-EUR currency")
    func eurosAppliesRate() {
        #expect(CurrencyConversion.euros(value: 10, fromCurrency: "USD", rate: 0.9) == 9)
    }

    @Test("euros returns nil when a non-EUR currency has no rate")
    func eurosMissingRate() {
        #expect(CurrencyConversion.euros(value: 10, fromCurrency: "USD", rate: nil) == nil)
    }
}
