import Foundation

/// Synthetic ISIN for S&P 500 index levels stored in the prices table (benchmark comparison).
let SP500IndexIsin = "INDEX:SP500"
/// Synthetic ISIN for Gold index levels (benchmark comparison).
let GoldIndexIsin = "INDEX:GOLD"
/// Synthetic ISIN for Brent crude levels (Gold/Oil ratio). Brent, not WTI: WTI went negative in April 2020.
let OilBrentIndexIsin = "INDEX:OIL_BRENT"
/// Synthetic ISIN for MSCI World index levels (benchmark comparison).
let MSCIWorldIndexIsin = "INDEX:MSCI_WORLD"

// MARK: - Instrument
struct Instrument: Identifiable, Codable, Hashable {
    var id: String { isin }
    let isin: String
    var ticker: String?
    var name: String?
    var currency: String?
    var quadrantId: Int?
    
    var displayName: String {
        // Empty names were stored by older lookups; fall through to ticker / ISIN.
        let base = [name, ticker].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? isin
        // Gecko no longer in AuCOFFRE; price is estimated from Vera Silver 1 once
        if isin == "COIN:GECKO_SILVER_1OZ" {
            return "\(base) (est. Vera Silver 1 oz)"
        }
        return base
    }
}

// MARK: - Price
struct Price: Identifiable, Codable {
    var id: Int?
    let isin: String
    let date: String
    let value: Double
    let currency: String?
}

// MARK: - Exchange Rate
struct ExchangeRate: Identifiable, Codable {
    var id: Int?
    let date: String
    let fromCurrency: String
    let toCurrency: String
    let rate: Double
}

// MARK: - Quadrant
struct Quadrant: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
}

// MARK: - Bank Account
struct BankAccount: Identifiable, Codable, Hashable {
    let id: Int
    let bankName: String
    let accountName: String
    
    var displayName: String {
        "\(bankName) - \(accountName)"
    }
}

/// Identifiable selection for opening the edit-holding sheet (macOS) or destination (iOS).
struct HoldingEditItem: Identifiable, Hashable {
    let accountId: Int
    let isin: String
    var id: String { "\(accountId)-\(isin)" }
}

// MARK: - Holding
struct Holding: Identifiable, Codable {
    var id: Int?
    let accountId: Int
    let isin: String
    var quantity: Double
    var purchaseDate: String?
    var purchasePrice: Double?
    var lastUpdated: String?
}

// MARK: - Holding Transaction
enum HoldingTransactionKind: String, Codable, CaseIterable {
    case buy
    case sell
    case opening
    case adjustment

    var isPurchase: Bool {
        self == .buy || self == .opening || self == .adjustment
    }
}

/// A dated position operation. Positive deltas add units and negative deltas remove them.
/// Transactions are the source of truth; `Holding.quantity` is a derived cache.
struct HoldingTransaction: Identifiable, Codable {
    var id: Int?
    let accountId: Int
    let isin: String
    let date: String
    let quantityDelta: Double
    let unitPrice: Double?
    let createdAt: String?
    var kind: HoldingTransactionKind = .adjustment
    var fees: Double? = nil
    var note: String? = nil

    var absoluteQuantity: Double { abs(quantityDelta) }
    var isEstimatedOpening: Bool {
        kind == .opening && note == HoldingLedger.estimatedOpeningNote
    }
}

// MARK: - Holding with Details (for display)
struct HoldingDetail: Identifiable {
    var id: String { "\(accountId)-\(isin)" }
    let accountId: Int
    let isin: String
    let instrumentName: String
    let instrumentCurrency: String?
    let ticker: String?
    let quantity: Double
    let currentPrice: Double?
    let previousPrice: Double?
    let priceDate: String?
    
    // EUR-converted values (pre-calculated)
    let currentValueEUR: Double?
    let previousValueEUR: Double?
    
    var currentValue: Double? {
        guard let price = currentPrice else { return nil }
        return quantity * price
    }
    
    var changePercentEUR: Double? {
        guard let current = currentValueEUR, let previous = previousValueEUR, previous > 0 else { return nil }
        return ((current - previous) / previous) * 100
    }
}

// MARK: - Market Data Result
struct MarketDataResult {
    let isin: String
    var ticker: String?
    var name: String?
    var value: Double?
    var currency: String?
    var date: String
    /// When value is nil, optional reason for debugging (e.g. "Yahoo: HTTP 403", "The request timed out.").
    var failureReason: String? = nil
}

// MARK: - Report Period
enum ReportPeriod: String, CaseIterable, Identifiable {
    case oneDay = "1Day"
    case oneWeek = "1Week"
    case oneMonth = "1Month"
    case threeMonths = "3Months"
    case sixMonths = "6Months"
    case oneYear = "1Year"
    case yearToDate = "1Jan"
    case all = "All"
    
    var id: String { rawValue }
    
    var displayName: String {
        switch self {
        case .oneDay: return L10n.period1Day
        case .oneWeek: return L10n.period1Week
        case .oneMonth: return L10n.period1Month
        case .threeMonths: return L10n.period3Months
        case .sixMonths: return L10n.period6Months
        case .oneYear: return L10n.period1Year
        case .yearToDate: return L10n.periodYearToDate
        case .all: return L10n.periodAll
        }
    }
    
    /// Chip label for compact period pickers ("1W", "YTD"); full name stays in `displayName`.
    var shortName: String {
        switch self {
        case .oneDay: return L10n.periodShort1Day
        case .oneWeek: return L10n.periodShort1Week
        case .oneMonth: return L10n.periodShort1Month
        case .threeMonths: return L10n.periodShort3Months
        case .sixMonths: return L10n.periodShort6Months
        case .oneYear: return L10n.periodShort1Year
        case .yearToDate: return L10n.periodShortYearToDate
        case .all: return L10n.periodShortAll
        }
    }
    
    var comparisonDate: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        switch self {
        case .oneDay:
            return calendar.date(byAdding: .day, value: -1, to: today) ?? today
        case .oneWeek:
            return calendar.date(byAdding: .day, value: -7, to: today) ?? today
        case .oneMonth:
            return calendar.date(byAdding: .month, value: -1, to: today) ?? today
        case .threeMonths:
            return calendar.date(byAdding: .month, value: -3, to: today) ?? today
        case .sixMonths:
            return calendar.date(byAdding: .month, value: -6, to: today) ?? today
        case .oneYear:
            return calendar.date(byAdding: .year, value: -1, to: today) ?? today
        case .yearToDate:
            return calendar.date(from: DateComponents(year: calendar.component(.year, from: today), month: 1, day: 1)) ?? today
        case .all:
            return Date(timeIntervalSince1970: 0)
        }
    }
}

// MARK: - Quadrant Report Item
struct QuadrantReportItem: Identifiable {
    let id = UUID()
    let quadrant: Quadrant?
    let holdings: [HoldingDetail]
    
    // Legacy: totals grouped by currency (kept for backwards compatibility)
    var totalValue: [String: Double] {
        var totals: [String: Double] = [:]
        for holding in holdings {
            if let value = holding.currentValue, let currency = holding.instrumentCurrency {
                totals[currency, default: 0] += value
            }
        }
        return totals
    }
    
    // EUR totals (all values converted to EUR)
    var totalValueEUR: Double {
        holdings.compactMap { $0.currentValueEUR }.reduce(0, +)
    }
    
    var totalPreviousValueEUR: Double {
        holdings.compactMap { $0.previousValueEUR }.reduce(0, +)
    }
    
    var changePercentEUR: Double? {
        guard totalPreviousValueEUR > 0 else { return nil }
        return ((totalValueEUR - totalPreviousValueEUR) / totalPreviousValueEUR) * 100
    }
}
