import Foundation
#if canImport(SwiftSoup)
import SwiftSoup
#endif

// MARK: - Market Data Service
actor MarketDataService {
    static let shared = MarketDataService()
    
    private let session: URLSession
    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    
    private func log(_ message: String, isError: Bool = false) {
        AppLogger.marketDataLog(message, isError: isError)
    }
    
    /// Last error from a failed fetch (for diagnostics when refresh fails for all instruments).
    private var lastFetchError: String?
    
    /// Returns and clears the last stored fetch error. Call after a full refresh to show why all failed.
    func takeLastFetchError() -> String? {
        let err = lastFetchError
        lastFetchError = nil
        return err
    }
    
    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.httpAdditionalHeaders = ["User-Agent": userAgent]
        session = URLSession(configuration: config)
    }
    
    // MARK: - Constants
    static let troyOunceGrams = 31.1034768
    private static let supportedCurrencies: Set<String> = ["USD", "EUR", "GBP", "CHF", "JPY", "CAD", "AUD", "SGD", "HKD"]
    
    // MARK: - Helpers
    private func createRequest(url: URL, additionalHeaders: [(String, String)] = []) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        for (field, value) in additionalHeaders {
            request.setValue(value, forHTTPHeaderField: field)
        }
        return request
    }
    
    /// Set for iOS background refresh, which has about 30 seconds in total.
    /// Task-local so child tasks in a refresh batch inherit it.
    @TaskLocal static var isBackgroundBudget = false
    private static let backgroundRequestTimeout: TimeInterval = 8

    /// Executes a URLRequest with automatic retry on HTTP 429.
    /// Uses exponential backoff: 1s, 2s, 4s (up to maxRetries).
    /// Under the background budget: short timeout, no retries.
    private func performRequest(_ request: URLRequest, maxRetries: Int = 3) async throws -> (Data, URLResponse) {
        var request = request
        var maxRetries = maxRetries
        if Self.isBackgroundBudget {
            request.timeoutInterval = min(request.timeoutInterval, Self.backgroundRequestTimeout)
            maxRetries = 0
        }
        var lastError: Error?
        for attempt in 0...maxRetries {
            try Task.checkCancellation()
            if attempt > 0 {
                let delay = UInt64(pow(2.0, Double(attempt - 1))) * 1_000_000_000
                log("[HTTP] Rate limited (429), retrying in \(Int(pow(2.0, Double(attempt - 1))))s...")
                try await Task.sleep(nanoseconds: delay)
            }
            do {
                let (data, response) = try await session.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode == 429 {
                    lastError = URLError(.resourceUnavailable)
                    continue
                }
                return (data, response)
            } catch {
                if lastFetchError == nil {
                    lastFetchError = error.localizedDescription
                }
                throw error
            }
        }
        let err = lastError ?? URLError(.unknown)
        if lastFetchError == nil {
            lastFetchError = err.localizedDescription
        }
        throw err
    }
    
    /// Convenience: performs a GET request to a URL with automatic 429 retry.
    private func performRequest(from url: URL, maxRetries: Int = 3) async throws -> (Data, URLResponse) {
        let request = createRequest(url: url)
        return try await performRequest(request, maxRetries: maxRetries)
    }
    
    /// Parses Yahoo Finance chart JSON response into timestamps, close prices, currency, and full result dictionary.
    private func parseYahooChartJSON(_ data: Data) -> (timestamps: [Int], closes: [Double?], currency: String, result: [String: Any])? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = json["chart"] as? [String: Any],
              let results = chart["result"] as? [[String: Any]],
              let result = results.first,
              let meta = result["meta"] as? [String: Any],
              let currency = meta["currency"] as? String,
              let timestamps = result["timestamp"] as? [Int],
              let indicators = result["indicators"] as? [String: Any],
              let quotes = indicators["quote"] as? [[String: Any]],
              let quote = quotes.first,
              let closes = quote["close"] as? [Double?] else {
            return nil
        }
        return (timestamps, closes, currency, result)
    }
    
    /// Extracts price and currency from chart response meta only. Use when chart returns 200 but has no timestamp/indicators (e.g. quote API returns 401).
    private func parseYahooChartMetaOnly(_ data: Data) -> (price: Double, currency: String)? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = json["chart"] as? [String: Any],
              let results = chart["result"] as? [[String: Any]],
              let result = results.first,
              let meta = result["meta"] as? [String: Any],
              let currency = meta["currency"] as? String, !currency.isEmpty else {
            return nil
        }
        func number(from key: String) -> Double? {
            if let d = meta[key] as? Double { return d }
            if let i = meta[key] as? Int { return Double(i) }
            if let s = meta[key] as? String { return Double(s) }
            return nil
        }
        guard let price = number(from: "regularMarketPrice")
            ?? number(from: "previousClose")
            ?? number(from: "chartPreviousClose"), price > 0 else {
            return nil
        }
        return (price, currency)
    }
    
    /// Parses Yahoo Finance quote API response. Use when chart API returns 200 but has no chart data (e.g. some funds).
    /// Accepts price as Double, Int, or String; currency optional (defaults to USD). Tries multiple price keys.
    private func parseYahooQuoteJSON(_ data: Data) -> (price: Double, currency: String, date: String)? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let quoteResponse = json["quoteResponse"] as? [String: Any],
              let rawResults = quoteResponse["result"] as? [Any] else {
            return nil
        }
        guard let first = rawResults.lazy.compactMap({ $0 as? [String: Any] }).first else {
            return nil
        }
        func number(from key: String) -> Double? {
            if let d = first[key] as? Double { return d }
            if let i = first[key] as? Int { return Double(i) }
            if let s = first[key] as? String { return Double(s) }
            return nil
        }
        let price: Double? = number(from: "regularMarketPrice")
            ?? number(from: "regularMarketPreviousClose")
            ?? number(from: "previousClose")
            ?? number(from: "ask")
            ?? number(from: "bid")
        guard let p = price, p > 0 else { return nil }
        let currency: String = (first["currency"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (first["quoteCurrency"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? "USD"
        let today = AppDateFormatter.todayString
        let date: String = {
            if let time = first["regularMarketTime"] as? TimeInterval, time > 0 {
                return AppDateFormatter.yearMonthDay.string(from: Date(timeIntervalSince1970: time))
            }
            if let time = first["regularMarketTime"] as? Int, time > 0 {
                return AppDateFormatter.yearMonthDay.string(from: Date(timeIntervalSince1970: TimeInterval(time)))
            }
            return today
        }()
        return (p, currency, date)
    }
    
    /// Returns a short diagnostic string for a failed quote response (status + result count / reason). No PII.
    private func describeYahooQuoteResponse(data: Data, statusCode: Int?) -> String {
        let status = statusCode.map { "\($0)" } ?? "no response"
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let quoteResponse = json["quoteResponse"] as? [String: Any],
              let rawResults = quoteResponse["result"] as? [Any] else {
            return "quote: \(status), body not quoteResponse.result"
        }
        let count = rawResults.count
        guard let first = rawResults.lazy.compactMap({ $0 as? [String: Any] }).first else {
            return "quote: \(status), result count=\(count), no valid first object"
        }
        let priceKeys = ["regularMarketPrice", "regularMarketPreviousClose", "previousClose", "ask", "bid"]
        let hasPrice = priceKeys.contains { first[$0] != nil && !(first[$0] is NSNull) }
        if hasPrice {
            return "quote: \(status), result count=\(count), has price key but parse failed"
        }
        return "quote: \(status), result count=\(count), no price in first object"
    }
    
    /// Returns a short diagnostic string for a failed chart response. No PII.
    private func describeYahooChartResponse(data: Data, statusCode: Int?) -> String {
        let status = statusCode.map { "\($0)" } ?? "no response"
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = json["chart"] as? [String: Any],
              let results = chart["result"] as? [Any] else {
            return "chart: \(status), body not chart.result"
        }
        let count = results.count
        if count == 0 { return "chart: \(status), result count=0" }
        guard let first = results.first as? [String: Any] else {
            return "chart: \(status), result count=\(count), first not object"
        }
        let hasMeta = first["meta"] != nil
        let hasTimestamp = (first["timestamp"] as? [Int])?.isEmpty == false
        let hasIndicators = (first["indicators"] as? [String: Any])?["quote"] != nil
        return "chart: \(status), result count=\(count), meta=\(hasMeta), timestamp=\(hasTimestamp), indicators=\(hasIndicators)"
    }
    
    /// Writes last failed Yahoo responses to a file for inspection. Call when Yahoo fetch failed.
    private func writeYahooDebugFile(ticker: String, quoteData: Data?, quoteStatus: Int?, chartData: Data?, chartStatus: Int?) {
        let limit = 1200
        var lines: [String] = [
            "ticker: \(ticker)",
            "quote status: \(quoteStatus.map { "\($0)" } ?? "nil")",
            "chart status: \(chartStatus.map { "\($0)" } ?? "nil")",
            ""
        ]
        if let d = quoteData {
            let snippet = String(data: d.prefix(limit), encoding: .utf8) ?? "<invalid UTF-8>"
            lines.append("--- quote body (first \(min(d.count, limit)) bytes) ---")
            lines.append(snippet)
            if d.count > limit { lines.append("... [truncated]") }
            lines.append("")
        }
        if let d = chartData {
            let snippet = String(data: d.prefix(limit), encoding: .utf8) ?? "<invalid UTF-8>"
            lines.append("--- chart body (first \(min(d.count, limit)) bytes) ---")
            lines.append(snippet)
            if d.count > limit { lines.append("... [truncated]") }
        }
        let content = lines.joined(separator: "\n")
        let name = "yahoo_debug_last.txt"
        if let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            let file = dir.appendingPathComponent(name)
            try? content.write(to: file, atomically: true, encoding: .utf8)
        }
    }
    
    /// When identifier is "ISIN:CURRENCY" (e.g. LU0169518387:USD), returns the 12-char ISIN for FT/search; otherwise returns the original.
    private func coreIsinForLookup(_ isin: String) -> String {
        if let colonIndex = isin.firstIndex(of: ":"), colonIndex == isin.index(isin.startIndex, offsetBy: 12) {
            let prefix = String(isin[..<colonIndex])
            if prefix.count == 12, prefix.allSatisfy({ $0.isLetter || $0.isNumber }) {
                return prefix
            }
        }
        return isin
    }
    
    /// Percent-encodes a ticker for use in URLs (e.g. "LU0169518387:USD" → "LU0169518387%3AUSD").
    private func urlEncodedTicker(_ ticker: String) -> String {
        ticker.addingPercentEncoding(withAllowedCharacters: CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "?"))) ?? ticker
    }
    
    /// Extract desired currency from identifier suffix (e.g. "LU0169518387:USD" → "USD", "LU0169518387" → nil).
    private func desiredCurrencyFromIdentifier(_ isin: String) -> String? {
        guard let colonIdx = isin.firstIndex(of: ":"), isin.distance(from: isin.startIndex, to: colonIdx) == 12 else { return nil }
        let suffix = String(isin[isin.index(after: colonIdx)...]).uppercased()
        return Self.supportedCurrencies.contains(suffix) ? suffix : nil
    }
    
    // MARK: - Fetch Market Data
    func fetchData(isin: String, ticker: String? = nil) async -> MarketDataResult {
        let today = AppDateFormatter.todayString
        let coreIsin = coreIsinForLookup(isin)
        
        // Special case: Veracash Gold Premium
        if isin == "VERACASH:GOLD_PREMIUM" {
            let value = await scrapeVeracashGold(premium: true)
            return MarketDataResult(
                isin: isin,
                ticker: "VERACASH_GOLD_PREM",
                name: "Veracash Gold Premium Gram",
                value: value,
                currency: "EUR",
                date: today,
                failureReason: value == nil ? (lastFetchError ?? "Veracash scrape failed") : nil
            )
        }
        
        // Special case: Veracash Gold Spot
        if isin == "VERACASH:GOLD_SPOT" {
            let value = await scrapeVeracashGold(premium: false)
            return MarketDataResult(
                isin: isin,
                ticker: "VERACASH_GOLD_SPOT",
                name: "Veracash Gold Spot Gram",
                value: value,
                currency: "EUR",
                date: today,
                failureReason: value == nil ? (lastFetchError ?? "Veracash scrape failed") : nil
            )
        }
        
        // Special case: Veracash Silver
        if isin == "VERACASH:SILVER_SPOT" {
            let value = await scrapeVeracashSilver()
            return MarketDataResult(
                isin: isin,
                ticker: "VERACASH_SILVER_SPOT",
                name: "Veracash Silver Spot Gram",
                value: value,
                currency: "EUR",
                date: today,
                failureReason: value == nil ? (lastFetchError ?? "Veracash scrape failed") : nil
            )
        }
        
        // Special case: AuCOFFRE coins (Napoleon, Vera Max, Gecko, Gold Bar)
        if isin.starts(with: "COIN:") {
            return await scrapeAuCoffreCoin(isin: isin)
        }
        
        let isValidIsin = coreIsin.count == 12 && coreIsin.allSatisfy { $0.isLetter || $0.isNumber }
        let desiredCurrency = desiredCurrencyFromIdentifier(isin)
        log("[MarketData] Fetching data for ISIN: \(isin), coreIsin: \(coreIsin), isValidIsin: \(isValidIsin), desiredCurrency: \(desiredCurrency ?? "any")")
        
        // For ISINs (including "ISIN:CURRENCY" like LU0169518387:USD), try Financial Times first
        if isValidIsin {
            // First try FT with full identifier (e.g. LU0169518387:USD) – FT may have a separate page
            if desiredCurrency != nil && isin != coreIsin {
                log("[MarketData] Trying FT with full identifier \(isin)...")
                if let ftResult = await scrapeFT(isin: isin) {
                    if let ftCurrency = ftResult.currency, ftCurrency.uppercased() == desiredCurrency {
                        log("[MarketData] FT SUCCESS for \(isin): \(ftResult.value ?? -1) \(ftCurrency)")
                        return MarketDataResult(isin: isin, ticker: ftResult.ticker, name: ftResult.name, value: ftResult.value, currency: ftResult.currency, date: ftResult.date)
                    } else {
                        log("[MarketData] FT returned \(ftResult.currency ?? "?") but need \(desiredCurrency!) – skipping")
                    }
                }
            }
            
            // Then try FT with core ISIN (skip if currency doesn't match when a specific currency is desired)
            log("[MarketData] Trying FT for \(coreIsin)...")
            if let ftResult = await scrapeFT(isin: coreIsin) {
                if let desired = desiredCurrency, let ftCurrency = ftResult.currency, ftCurrency.uppercased() != desired {
                    log("[MarketData] FT returned \(ftCurrency) but need \(desired) – skipping FT")
                } else {
                    log("[MarketData] FT SUCCESS for \(coreIsin): \(ftResult.value ?? -1) \(ftResult.currency ?? "?")")
                    return MarketDataResult(isin: isin, ticker: ftResult.ticker, name: ftResult.name, value: ftResult.value, currency: ftResult.currency, date: ftResult.date)
                }
            } else {
                log("[MarketData] FT FAILED for \(coreIsin)")
            }
        }
        
        // Resolve ticker if not provided (search by core ISIN so Yahoo finds the fund)
        var resolvedTicker = ticker
        if resolvedTicker == nil || resolvedTicker == "N/A" {
            log("[MarketData] Resolving ticker for \(coreIsin)...")
            resolvedTicker = await resolveIsinToTicker(isin: coreIsin)
            log("[MarketData] Resolved ticker: \(resolvedTicker ?? "nil")")
        }
        if resolvedTicker == nil && !isValidIsin {
            resolvedTicker = isin
        }
        
        // Try Yahoo Finance (URL-encode ticker so symbols like LU0169518387:USD work)
        if let tickerSymbol = resolvedTicker {
            log("[MarketData] Trying Yahoo Finance for \(tickerSymbol)...")
            if let yahooResult = await fetchYahooFinance(ticker: tickerSymbol, isin: isin) {
                log("[MarketData] Yahoo SUCCESS for \(tickerSymbol): \(yahooResult.value ?? -1)")
                return yahooResult
            }
            log("[MarketData] Yahoo FAILED for \(tickerSymbol)")
        }
        
        // Fallback to FT for ISINs (only if no specific currency requested, or currency matches)
        log("[MarketData] Trying FT fallback for \(coreIsin)...")
        if let ftResult = await scrapeFT(isin: coreIsin) {
            if let desired = desiredCurrency, let ftCurrency = ftResult.currency, ftCurrency.uppercased() != desired {
                log("[MarketData] FT fallback returned \(ftCurrency) but need \(desired) – skipping")
            } else {
                log("[MarketData] FT fallback SUCCESS for \(coreIsin)")
                return MarketDataResult(isin: isin, ticker: ftResult.ticker, name: ftResult.name, value: ftResult.value, currency: ftResult.currency, date: ftResult.date)
            }
        }
        
        // Return empty result with last error for debugging
        let reason = lastFetchError ?? "All sources failed"
        log("[MarketData] ALL METHODS FAILED for \(isin): \(reason)")
        return MarketDataResult(
            isin: isin,
            ticker: resolvedTicker,
            name: nil,
            value: nil,
            currency: nil,
            date: today,
            failureReason: reason
        )
    }
    
    // MARK: - Yahoo Finance
    private func fetchYahooFinance(ticker: String, isin: String) async -> MarketDataResult? {
        let today = AppDateFormatter.todayString
        let encoded = urlEncodedTicker(ticker)
        var lastQuoteData: Data?
        var lastQuoteStatus: Int?
        
        // Try quote API first — many symbols (e.g. LU0169518387.SG) have quote but no chart data.
        var quoteComponents = URLComponents(string: "https://query1.finance.yahoo.com/v7/finance/quote")
        quoteComponents?.queryItems = [URLQueryItem(name: "symbols", value: ticker)]
        if let quoteUrl = quoteComponents?.url {
            do {
                let (quoteData, quoteResponse) = try await performRequest(from: quoteUrl)
                let qStatus = (quoteResponse as? HTTPURLResponse)?.statusCode
                lastQuoteData = quoteData
                lastQuoteStatus = qStatus
                if qStatus == 200, let quoteParsed = parseYahooQuoteJSON(quoteData) {
                    let name = await fetchYahooName(ticker: ticker)
                    return MarketDataResult(
                        isin: isin,
                        ticker: ticker,
                        name: name,
                        value: quoteParsed.price,
                        currency: quoteParsed.currency,
                        date: quoteParsed.date
                    )
                }
            } catch {
                // Continue to chart API
            }
        }
        
        // Fallback: chart API (has timestamps and history; some symbols only have chart)
        guard let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?interval=1d&range=5d") else { return nil }
        
        do {
            let (data, response) = try await performRequest(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                if lastFetchError == nil { lastFetchError = "Yahoo: no HTTP response" }
                return nil
            }
            guard httpResponse.statusCode == 200 else {
                if lastFetchError == nil { lastFetchError = "Yahoo: HTTP \(httpResponse.statusCode)" }
                return nil
            }
            
            if let parsed = parseYahooChartJSON(data) {
                let (timestamps, closes, currency, result) = parsed
                var price: Double?
                var priceDate = today
                if let meta = result["meta"] as? [String: Any] {
                    price = meta["regularMarketPrice"] as? Double
                }
                if price == nil {
                    price = closes.compactMap { $0 }.last
                }
                if let lastTimestamp = timestamps.last {
                    let date = Date(timeIntervalSince1970: TimeInterval(lastTimestamp))
                    priceDate = AppDateFormatter.yearMonthDay.string(from: date)
                }
                let name = await yahooName(chartData: data, ticker: ticker)
                if let finalPrice = price {
                    return MarketDataResult(
                        isin: isin,
                        ticker: ticker,
                        name: name,
                        value: finalPrice,
                        currency: currency,
                        date: priceDate
                    )
                }
            }
            // Chart 200 but no time series (timestamp=false). Use meta.regularMarketPrice when quote returns 401.
            if let metaOnly = parseYahooChartMetaOnly(data) {
                let name = await yahooName(chartData: data, ticker: ticker)
                return MarketDataResult(
                    isin: isin,
                    ticker: ticker,
                    name: name,
                    value: metaOnly.price,
                    currency: metaOnly.currency,
                    date: today
                )
            }
            let quoteDiag = lastQuoteData.map { describeYahooQuoteResponse(data: $0, statusCode: lastQuoteStatus) } ?? "quote: not tried or threw"
            let chartDiag = describeYahooChartResponse(data: data, statusCode: httpResponse.statusCode)
            if lastFetchError == nil { lastFetchError = "Yahoo: \(quoteDiag); \(chartDiag)" }
            writeYahooDebugFile(ticker: ticker, quoteData: lastQuoteData, quoteStatus: lastQuoteStatus, chartData: data, chartStatus: httpResponse.statusCode)
            return nil
        } catch {
            if lastFetchError == nil { lastFetchError = error.localizedDescription }
            log("Yahoo Finance error for \(ticker): \(error)")
            return nil
        }
    }
    
    /// The chart response already carries `longName` / `shortName` in its meta. Use it before
    /// asking the quote API, which Yahoo often rejects without a crumb (HTTP 401).
    private func yahooName(chartData: Data, ticker: String) async -> String? {
        if let json = try? JSONSerialization.jsonObject(with: chartData) as? [String: Any],
           let chart = json["chart"] as? [String: Any],
           let results = chart["result"] as? [[String: Any]],
           let meta = results.first?["meta"] as? [String: Any] {
            for key in ["longName", "shortName"] {
                if let name = (meta[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                    return name
                }
            }
        }
        return await fetchYahooName(ticker: ticker)
    }

    private func fetchYahooName(ticker: String) async -> String? {
        let encoded = urlEncodedTicker(ticker)
        guard let url = URL(string: "https://query1.finance.yahoo.com/v7/finance/quote?symbols=\(encoded)") else { return nil }
        
        do {
            let (data, _) = try await performRequest(from: url)
            
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let quoteResponse = json["quoteResponse"] as? [String: Any],
               let results = quoteResponse["result"] as? [[String: Any]],
               let first = results.first {
                return first["longName"] as? String ?? first["shortName"] as? String
            }
        } catch {
            // Ignore name fetch errors
        }
        return nil
    }
    
    // MARK: - ISIN to Ticker Resolution
    func resolveIsinToTicker(isin: String) async -> String? {
        let encoded = isin.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? isin
        guard let url = URL(string: "https://query2.finance.yahoo.com/v1/finance/search?q=\(encoded)") else {
            log("[Yahoo Search] Invalid URL for \(isin)")
            return nil
        }
        
        let request = createRequest(url: url)
        
        do {
            let (data, response) = try await performRequest(request)
            
            if let httpResponse = response as? HTTPURLResponse {
                log("[Yahoo Search] HTTP status: \(httpResponse.statusCode)")
            }
            
            if let responseStr = String(data: data, encoding: .utf8) {
                log("[Yahoo Search] Response: \(responseStr.prefix(200))...")
            }
            
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let quotes = json["quotes"] as? [[String: Any]] {
                log("[Yahoo Search] Found \(quotes.count) quotes")
                if let first = quotes.first,
                   let symbol = first["symbol"] as? String {
                    log("[Yahoo Search] Resolved to: \(symbol)")
                    return symbol
                }
            }
        } catch {
            log("[Yahoo Search] Error: \(error)")
        }
        log("[Yahoo Search] Failed to resolve \(isin)")
        return nil
    }
    
    // MARK: - Financial Times Scraping
#if canImport(SwiftSoup)
    private func scrapeFT(isin: String) async -> MarketDataResult? {
        let today = AppDateFormatter.todayString
        
        // Try both funds and ETFs pages (FT may redirect between them)
        let urls = [
            "https://markets.ft.com/data/funds/tearsheet/summary?s=\(isin)",
            "https://markets.ft.com/data/etfs/tearsheet/summary?s=\(isin)"
        ]
        
        for urlString in urls {
            guard let url = URL(string: urlString) else { continue }
            log("[FT] Trying URL: \(urlString)")
            
            let request = createRequest(url: url, additionalHeaders: [("Accept", "text/html,application/xhtml+xml")])
            
            do {
                let (data, response) = try await performRequest(request)
                
                guard let httpResponse = response as? HTTPURLResponse else {
                    log("[FT] No HTTP response")
                    continue
                }
                
                log("[FT] HTTP status: \(httpResponse.statusCode), final URL: \(httpResponse.url?.absoluteString ?? "?")")
                
                guard (200...399).contains(httpResponse.statusCode),
                      let html = String(data: data, encoding: .utf8) else {
                    log("[FT] Bad status or no HTML, data size: \(data.count)")
                    continue
                }
                
                log("[FT] HTML size: \(html.count) chars")
                
                let doc = try SwiftSoup.parse(html)
                
                // Check for error page
                if let title = try? doc.title() {
                    log("[FT] Page title: \(title)")
                    if title.contains("Error") {
                        continue
                    }
                }
                
                // Parse price - find the row whose label is "Price (EUR)" etc.
                let labelElements = try doc.select("span.mod-ui-data-list__label")
                let valueElements = try doc.select("span.mod-ui-data-list__value")
                log("[FT] Found \(labelElements.count) labels, \(valueElements.count) values")
                
                var price: Double?
                var currency = "EUR"
                for i in 0..<labelElements.count {
                    let label = labelElements.get(i)
                    let labelText = try label.text()
                    guard labelText.contains("Price (") else { continue }
                    // Pair the label with the value in its own row. FT now emits more
                    // labels than values, so matching by index read the volume ("11.02k").
                    guard let valueElement = try label.parent()?.select("span.mod-ui-data-list__value").first() else { continue }
                    let valueText = try valueElement.text()
                    log("[FT] Label[\(i)]: '\(labelText)' = '\(valueText)'")
                    let cleanValue = valueText.replacingOccurrences(of: ",", with: "")
                    price = Double(cleanValue)
                    if labelText.contains("USD") { currency = "USD" }
                    else if labelText.contains("EUR") { currency = "EUR" }
                    else if labelText.contains("GBP") { currency = "GBP" }
                    else if labelText.contains("CHF") { currency = "CHF" }
                    else if labelText.contains("JPY") { currency = "JPY" }
                    log("[FT] Found price: \(price ?? -1) \(currency)")
                    break
                }
                
                guard let finalPrice = price else {
                    log("[FT] No price found in labels")
                    continue
                }
                
                // Parse name
                var name: String?
                if let nameElement = try? doc.select("h1.mod-tearsheet-overview__header__name").first() {
                    name = try? nameElement.text()
                }
                log("[FT] Success: \(name ?? "?") = \(finalPrice) \(currency)")
                
                return MarketDataResult(
                    isin: isin,
                    ticker: "N/A",
                    name: name,
                    value: finalPrice,
                    currency: currency,
                    date: today
                )
            } catch {
                log("[FT] Exception for \(isin) at \(urlString): \(error)")
                continue
            }
        }
        
        log("[FT] All URLs failed for \(isin)")
        return nil
    }
#else
    private func scrapeFT(isin: String) async -> MarketDataResult? {
        // SwiftSoup not available; skip FT scraping
        return nil
    }
#endif
    
    // MARK: - Veracash Scraping
#if canImport(SwiftSoup)
    private func scrapeVeracashGold(premium: Bool) async -> Double? {
        let url = URL(string: "https://www.veracash.com/gold-price-and-chart")!
        var request = createRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 30
        
        do {
            let (data, _) = try await performRequest(request)
            guard let html = String(data: data, encoding: .utf8) else { return nil }
            
            let doc = try SwiftSoup.parse(html)
            
            // Helper to check text and extract price
            func checkText(_ text: String) -> Double? {
                // For premium gold, look for "GoldPremium" or similar
                if premium {
                    if text.contains("GoldPremium") || (text.contains("Gold") && text.contains("Premium")) {
                        if let price = extractEuroPrice(from: text) {
                            // Check if it's per gram or per ounce
                            if text.lowercased().contains("ounce") {
                                return price / Self.troyOunceGrams // Convert troy ounce to gram
                            }
                            return price
                        }
                    }
                } else {
                    // For spot gold, look for gold price but exclude premium
                    if text.contains("Gold") && text.contains("€") && !text.contains("Premium") && !text.contains("GoldPremium") {
                        if let price = extractEuroPrice(from: text) {
                            if text.lowercased().contains("ounce") {
                                return price / Self.troyOunceGrams
                            }
                            return price
                        }
                    }
                }
                return nil
            }
            
            // 1. Look for list items (Mobile/List view)
            for li in try doc.select("li") {
                if let price = checkText(try li.text()) {
                    return price
                }
            }
            
            // 2. Fallback: Look for table rows (Desktop/Table view)
            for tr in try doc.select("tr") {
                if let price = checkText(try tr.text()) {
                    return price
                }
            }
            
        } catch {
            log("Veracash gold scraping failed: \(error)")
        }
        return nil
    }
#else
    private func scrapeVeracashGold(premium: Bool) async -> Double? {
        // SwiftSoup not available; skip Veracash scraping
        return nil
    }
#endif
#if canImport(SwiftSoup)
    private func scrapeVeracashSilver() async -> Double? {
        let url = URL(string: "https://www.veracash.com/gold-price-and-chart")!
        var request = createRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 30
        
        do {
            let (data, _) = try await performRequest(request)
            guard let html = String(data: data, encoding: .utf8) else { return nil }
            
            let doc = try SwiftSoup.parse(html)
            
            func checkText(_ text: String) -> Double? {
                if text.contains("Silver") && text.contains("€") {
                    if let price = extractEuroPrice(from: text) {
                        if text.lowercased().contains("ounce") {
                            return price / Self.troyOunceGrams
                        }
                        return price
                    }
                }
                return nil
            }
            
            for li in try doc.select("li") {
                if let price = checkText(try li.text()) { return price }
            }
            
            for tr in try doc.select("tr") {
                if let price = checkText(try tr.text()) { return price }
            }
        } catch {
            log("Veracash silver scraping failed: \(error)")
        }
        return nil
    }
#else
    private func scrapeVeracashSilver() async -> Double? {
        // SwiftSoup not available; skip Veracash scraping
        return nil
    }
#endif
    
    // MARK: - AuCOFFRE Coins
    // AuCOFFRE pages no longer contain prices: they are loaded from JSON endpoints.
    // `familyID` identifies the product on both the valuation and quotation pages.
    private static let coinConfigs: [String: (familyID: String, name: String, ticker: String)] = [
        "COIN:NAPOLEON_20F": ("1", "Napoléon 20F", "NAPOLEON_20F"),
        "COIN:VERAMAX_GOLD_1/10OZ": ("187", "Vera Max 1/10 oz Or", "VERAMAX_GOLD"),
        // Gecko no longer in AuCOFFRE inventory; use Vera Silver 1 once as estimation
        "COIN:GECKO_SILVER_1OZ": ("197", "Vera Silver Gecko 1 oz", "GECKO_SILVER"),
        // Note: COIN:GOLD_BAR_1OZ uses Veracash gold spot price - handled separately below
    ]
    
    private static let auCoffreValuationURL = "https://www.aucoffre.com/wp-json/theme/v1/product-valuations"
    private static let auCoffreSeriesURL = "https://www.aucoffre.com/wp-json/ac-chart/v1/series"
    private static let auCoffreQuotationURL = "https://www.aucoffre.com/cours/categorie-supertype/graphique-cotation-"
    
    private func scrapeAuCoffreCoin(isin: String) async -> MarketDataResult {
        let today = AppDateFormatter.todayString
        
        // Special case: Gold bar uses Veracash spot price × troy ounce weight
        if isin == "COIN:GOLD_BAR_1OZ" {
            let gramPrice = await scrapeVeracashGold(premium: false)
            let ouncePrice = gramPrice.map { $0 * Self.troyOunceGrams } // Convert gram to troy ounce
            return MarketDataResult(
                isin: isin,
                ticker: "GOLD_BAR_1OZ",
                name: "Lingot Or 1 once (Veracash Spot)",
                value: ouncePrice,
                currency: "EUR",
                date: today
            )
        }
        
        guard let config = Self.coinConfigs[isin] else {
            return MarketDataResult(isin: isin, ticker: nil, name: nil, value: nil, currency: "EUR", date: today, failureReason: "Unknown coin")
        }
        
        func failure(_ reason: String) -> MarketDataResult {
            log("[AuCOFFRE] \(config.name): \(reason)")
            return MarketDataResult(isin: isin, ticker: config.ticker, name: config.name, value: nil, currency: "EUR", date: today, failureReason: reason)
        }
        
        guard let url = URL(string: "\(Self.auCoffreValuationURL)?ids=\(config.familyID)") else {
            return failure("Invalid AuCOFFRE URL")
        }
        let request = createRequest(url: url, additionalHeaders: [("Accept", "application/json")])
        
        do {
            // A "pending" family is being refreshed server-side: ask once more, as the website does
            for attempt in 0..<2 {
                let (data, response) = try await performRequest(request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200 else { return failure("AuCOFFRE HTTP \(status)") }
                
                if let valuation = Self.parseAuCoffreValuation(data, familyID: config.familyID) {
                    return MarketDataResult(isin: isin, ticker: config.ticker, name: config.name, value: valuation.value, currency: valuation.currency, date: valuation.date ?? today)
                }
                if attempt == 0 { try await Task.sleep(nanoseconds: 2_000_000_000) }
            }
            return failure("AuCOFFRE has no price available")
        } catch {
            return failure(error.localizedDescription)
        }
    }
    
    /// Parses `{"valuations":{"1":{"amount":<cents>,"currency":"EUR","valued_at":"<ISO 8601>"}}}`.
    static func parseAuCoffreValuation(_ data: Data, familyID: String) -> (value: Double, currency: String, date: String?)? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let valuations = json["valuations"] as? [String: Any],
              let valuation = valuations[familyID] as? [String: Any],
              let cents = (valuation["amount"] as? NSNumber)?.doubleValue, cents > 0,
              let currency = valuation["currency"] as? String else { return nil }
        // The date part of the timestamp is the quotation day
        let date = (valuation["valued_at"] as? String)
            .map { String($0.prefix(10)) }
            .flatMap { AppDateFormatter.yearMonthDay.date(from: $0) != nil ? $0 : nil }
        return (cents / 100, currency, date)
    }
    
    /// Daily history (1 year) from the chart endpoint. It requires the signed
    /// parameters embedded in the coin's quotation page.
    func scrapeAuCoffreHistorical(isin: String) async -> [Price] {
        guard let config = Self.coinConfigs[isin],
              let pageURL = URL(string: Self.auCoffreQuotationURL + config.familyID) else {
            log("[AuCOFFRE Historical] No history configured for \(isin)")
            return []
        }
        
        do {
            let (page, _) = try await performRequest(createRequest(url: pageURL, additionalHeaders: [("Accept", "text/html,application/xhtml+xml")]))
            guard let html = String(data: page, encoding: .utf8),
                  let seriesURL = Self.auCoffreSeriesRequestURL(fromPage: html) else {
                log("[AuCOFFRE Historical] Chart form not found for \(isin)")
                return []
            }
            let (data, _) = try await performRequest(createRequest(url: seriesURL, additionalHeaders: [("Accept", "application/json")]))
            let prices = Self.parseAuCoffreSeries(data, isin: isin)
            log("[AuCOFFRE Historical] Found \(prices.count) historical prices for \(isin)")
            return prices
        } catch {
            log("[AuCOFFRE Historical] Scraping error for \(isin): \(error)")
            return []
        }
    }
    
    static func auCoffreSeriesRequestURL(fromPage html: String) -> URL? {
        var items: [URLQueryItem] = []
        for name in ["locale", "series", "source", "params[product-type]", "params[ref]", "signature"] {
            let pattern = "name=\"\(NSRegularExpression.escapedPattern(for: name))\"\\s+value=\"([^\"]*)\""
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  let range = Range(match.range(at: 1), in: html) else { return nil }
            items.append(URLQueryItem(name: name, value: String(html[range])))
        }
        items.append(URLQueryItem(name: "currency", value: "eur"))
        items.append(URLQueryItem(name: "period", value: "1y"))
        var components = URLComponents(string: auCoffreSeriesURL)
        components?.queryItems = items
        return components?.url
    }
    
    /// Parses `{"candles":[[timestamp_ms, open, high, low, close], ...]}`, keeping one close per day.
    static func parseAuCoffreSeries(_ data: Data, isin: String) -> [Price] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candles = json["candles"] as? [[Any]] else { return [] }
        var closes: [String: Double] = [:]
        for candle in candles {
            guard candle.count >= 5,
                  let timestampMs = (candle[0] as? NSNumber)?.doubleValue,
                  let close = (candle[4] as? NSNumber)?.doubleValue, close > 0 else { continue }
            let day = AppDateFormatter.yearMonthDay.string(from: Date(timeIntervalSince1970: timestampMs / 1000))
            closes[day] = close
        }
        return closes
            .map { Price(id: nil, isin: isin, date: $0.key, value: $0.value, currency: "EUR") }
            .sorted { $0.date < $1.date }
    }
    
    private func extractEuroPrice(from text: String) -> Double? {
        // Extract price after € symbol
        guard let euroIndex = text.firstIndex(of: "€") else { return nil }
        let afterEuro = String(text[text.index(after: euroIndex)...])
        
        // Get the first number-like sequence
        var priceString = ""
        var foundDigit = false
        
        for char in afterEuro {
            if char.isNumber || char == "." || char == "," {
                foundDigit = true
                if char == "," {
                    priceString.append(".") // European decimal
                } else {
                    priceString.append(char)
                }
            } else if foundDigit && (char == " " || char == "/") {
                break
            }
        }
        
        return Double(priceString)
    }
    
    // MARK: - Exchange Rate
    func fetchExchangeRate(from fromCurrency: String, to toCurrency: String) async -> ExchangeRate? {
        let pair = "\(fromCurrency)\(toCurrency)=X"
        let today = AppDateFormatter.todayString
        
        let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(pair)?interval=1d&range=5d")!
        
        do {
            let (data, response) = try await performRequest(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return nil
            }
            
            guard let parsed = parseYahooChartJSON(data) else {
                return nil
            }
            
            let (timestamps, closes, _, result) = parsed
            
            var rate: Double?
            var rateDate = today
            
            // Get rate from meta
            if let meta = result["meta"] as? [String: Any] {
                rate = meta["regularMarketPrice"] as? Double
            }
            
            // Fallback to indicators
            if rate == nil {
                rate = closes.compactMap { $0 }.last
            }
            
            // Get date
            if let lastTimestamp = timestamps.last {
                let date = Date(timeIntervalSince1970: TimeInterval(lastTimestamp))
                rateDate = AppDateFormatter.yearMonthDay.string(from: date)
            }
            
            guard let finalRate = rate else { return nil }
            
            return ExchangeRate(
                id: nil,
                date: rateDate,
                fromCurrency: fromCurrency,
                toCurrency: toCurrency,
                rate: finalRate
            )
        } catch {
            log("Exchange rate fetch failed for \(pair): \(error)")
            return nil
        }
    }
    
    // MARK: - Historical Data
    
    /// Fetch historical gold futures prices from Yahoo Finance (GC=F).
    /// Used as a proxy for COIN:GOLD_BAR_1OZ historical data.
    /// Gold futures are priced in USD per troy ounce - we convert to EUR.
    private func fetchGoldFuturesHistory(isin: String, period: String = "1y", interval: String = "1mo") async -> [Price] {
        // Fetch gold futures (GC=F) - priced in USD per troy ounce
        let goldUrl = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/GC=F?interval=\(interval)&range=\(period)")!
        let fxUrl = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/EURUSD=X?interval=\(interval)&range=\(period)")!
        
        do {
            // Fetch gold prices and FX rates in parallel
            async let goldData = performRequest(from: goldUrl)
            async let fxData = performRequest(from: fxUrl)
            
            let (goldResult, fxResult) = try await (goldData, fxData)
            
            // Parse gold prices
            guard let goldParsed = parseYahooChartJSON(goldResult.0) else {
                log("[Gold Futures] Failed to parse gold futures data")
                return []
            }
            let (goldTimestamps, goldCloses, _, _) = goldParsed
            
            // Parse FX rates
            var fxRates: [String: Double] = [:]
            if let fxParsed = parseYahooChartJSON(fxResult.0) {
                let (fxTimestamps, fxCloses, _, _) = fxParsed
                
                for (index, timestamp) in fxTimestamps.enumerated() {
                    if let rate = fxCloses[index] {
                        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
                        let dateString = AppDateFormatter.yearMonthDay.string(from: date)
                        fxRates[dateString] = rate
                    }
                }
            }
            
            // Get most recent FX rate as fallback (use max date key)
            let currentFxRate = fxRates.keys.max().flatMap { fxRates[$0] } ?? 1.0
            
            // Convert gold prices from USD to EUR
            var prices: [Price] = []
            
            for (index, timestamp) in goldTimestamps.enumerated() {
                guard let usdPrice = goldCloses[index] else { continue }
                
                let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
                let dateString = AppDateFormatter.yearMonthDay.string(from: date)
                
                // Use date-specific FX rate or fallback to current
                let fxRate = fxRates[dateString] ?? currentFxRate
                let eurPrice = fxRate > 0 ? usdPrice / fxRate : usdPrice
                
                prices.append(Price(
                    id: nil,
                    isin: isin,
                    date: dateString,
                    value: round(eurPrice * 100) / 100,  // Round to 2 decimal places
                    currency: "EUR"
                ))
            }
            
            log("[Gold Futures] Found \(prices.count) historical prices (converted to EUR)")
            return prices
            
        } catch {
            log("[Gold Futures] Failed to fetch historical data: \(error)")
            return []
        }
    }
    
    func fetchHistoricalData(isin: String, ticker: String?, period: String = "1y", interval: String = "1mo") async -> [Price] {
        // Veracash - use XAUEUR=X proxy
        if isin.starts(with: "VERACASH:") {
            let proxyTicker = "XAUEUR=X"
            // Default to 0% premium (Spot)
            var premium: Double = 0.0
            
            if isin == "VERACASH:GOLD_PREMIUM" {
                premium = 0.038 // ~3.8% premium estimate
            }
            
            let prices = await fetchHistoricalPricesFromYahooChart(tickerSymbol: proxyTicker, isin: isin, period: period, interval: interval)
            
            // Convert per oz -> per gram and apply premium
            return prices.map { price in
                let gramPrice = (price.value / Self.troyOunceGrams) * (1.0 + premium)
                return Price(
                    id: price.id,
                    isin: isin,
                    date: price.date,
                    value: round(gramPrice * 100) / 100,
                    currency: price.currency
                )
            }
        }
        
        // AuCOFFRE coins - scrape historical data from quotation pages
        if isin.starts(with: "COIN:") {
            if isin == "COIN:GOLD_BAR_1OZ" {
                // Gold bar uses Yahoo Finance gold futures (GC=F) as proxy
                return await fetchGoldFuturesHistory(isin: isin, period: period, interval: interval)
            } else {
                // Other coins: scrape from AuCOFFRE (limited to ~6 months)
                return await scrapeAuCoffreHistorical(isin: isin)
            }
        }
        
        let coreIsin = coreIsinForLookup(isin)
        var resolvedTicker = ticker
        if resolvedTicker == nil || resolvedTicker == "N/A" {
            resolvedTicker = await resolveIsinToTicker(isin: coreIsin)
        }
        let isValidIsin = coreIsin.count == 12 && coreIsin.allSatisfy { $0.isLetter || $0.isNumber }
        if resolvedTicker == nil && !isValidIsin {
            resolvedTicker = isin
        }
        
        guard let primaryTicker = resolvedTicker else { return [] }
        
        // Try primary ticker first (e.g. LU0169518387.SG from Yahoo search)
        var prices = await fetchHistoricalPricesFromYahooChart(tickerSymbol: primaryTicker, isin: isin, period: period, interval: interval)
        
        // If no data and identifier is "ISIN:CURRENCY", try full identifier as Yahoo symbol (e.g. LU0169518387:USD)
        if prices.isEmpty && isin.contains(":"), primaryTicker != isin {
            log("[MarketData] No data for \(primaryTicker), trying full identifier as ticker: \(isin)")
            prices = await fetchHistoricalPricesFromYahooChart(tickerSymbol: isin, isin: isin, period: period, interval: interval)
        }
        
        // Last fallback: try core ISIN only (e.g. LU0169518387)
        if prices.isEmpty && isValidIsin && coreIsin != primaryTicker {
            log("[MarketData] No data for \(primaryTicker)/\(isin), trying core ISIN: \(coreIsin)")
            prices = await fetchHistoricalPricesFromYahooChart(tickerSymbol: coreIsin, isin: isin, period: period, interval: interval)
        }
        
        return prices
    }
    
    /// Fetches historical prices from Yahoo Finance for a single ticker symbol. Used by backfill to try multiple tickers with visible logging.
    func fetchHistoricalDataForTicker(isin: String, ticker: String, period: String = "1y", interval: String = "1mo") async -> [Price] {
        await fetchHistoricalPricesFromYahooChart(tickerSymbol: ticker, isin: isin, period: period, interval: interval)
    }
    
    private func fetchHistoricalPricesFromYahooChart(tickerSymbol: String, isin: String, period: String, interval: String) async -> [Price] {
        let encoded = urlEncodedTicker(tickerSymbol)
        guard let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?interval=\(interval)&range=\(period)") else { return [] }
        
        do {
            let (data, response) = try await performRequest(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return []
            }
            
            guard let parsed = parseYahooChartJSON(data) else {
                return []
            }
            
            let (timestamps, closes, currency, _) = parsed
            
            var prices: [Price] = []
            
            for (index, timestamp) in timestamps.enumerated() {
                guard let close = closes[index] else { continue }
                
                let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
                let dateString = AppDateFormatter.yearMonthDay.string(from: date)
                
                prices.append(Price(
                    id: nil,
                    isin: isin,
                    date: dateString,
                    value: close,
                    currency: currency
                ))
            }
            
            return prices
        } catch {
            log("Historical data fetch failed for \(tickerSymbol): \(error)")
            return []
        }
    }
    
    /// Fetches S&P 500 index daily history from Yahoo Finance (^GSPC) for benchmark comparison.
    /// Store with isin SP500IndexIsin; call in background after instrument price updates.
    func fetchSP500History(period: String = "2y", interval: String = "1d") async -> [Price] {
        await fetchHistoricalPricesFromYahooChart(tickerSymbol: "^GSPC", isin: SP500IndexIsin, period: period, interval: interval)
    }
    
    /// Fetches Gold daily history from Yahoo Finance (GC=F) for benchmark comparison.
    /// Store with isin GoldIndexIsin; call in background after instrument price updates.
    func fetchGoldHistory(period: String = "2y", interval: String = "1d") async -> [Price] {
        await fetchHistoricalPricesFromYahooChart(tickerSymbol: "GC=F", isin: GoldIndexIsin, period: period, interval: interval)
    }

    /// Fetches Brent crude futures history from Yahoo Finance (BZ=F), in USD per barrel.
    /// Store with isin OilBrentIndexIsin; used with gold for the Gold/Oil ratio.
    func fetchOilBrentHistory(period: String = "2y", interval: String = "1d") async -> [Price] {
        await fetchHistoricalPricesFromYahooChart(tickerSymbol: "BZ=F", isin: OilBrentIndexIsin, period: period, interval: interval)
    }

    /// Fetches MSCI World daily history from Yahoo Finance (URTH) for benchmark comparison.
    /// Store with isin MSCIWorldIndexIsin; call in background after instrument price updates.
    func fetchMSCIWorldHistory(period: String = "2y", interval: String = "1d") async -> [Price] {
        await fetchHistoricalPricesFromYahooChart(tickerSymbol: "URTH", isin: MSCIWorldIndexIsin, period: period, interval: interval)
    }
    
    func fetchHistoricalRates(from fromCurrency: String, to toCurrency: String, period: String = "1y", interval: String = "1mo") async -> [ExchangeRate] {
        let pair = "\(fromCurrency)\(toCurrency)=X"
        
        let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(pair)?interval=\(interval)&range=\(period)")!
        
        do {
            let (data, response) = try await performRequest(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return []
            }
            
            guard let parsed = parseYahooChartJSON(data) else {
                return []
            }
            
            let (timestamps, closes, _, _) = parsed
            
            var rates: [ExchangeRate] = []
            
            for (index, timestamp) in timestamps.enumerated() {
                guard let close = closes[index] else { continue }
                
                let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
                let dateString = AppDateFormatter.yearMonthDay.string(from: date)
                
                rates.append(ExchangeRate(
                    id: nil,
                    date: dateString,
                    fromCurrency: fromCurrency,
                    toCurrency: toCurrency,
                    rate: close
                ))
            }
            
            return rates
        } catch {
            log("Historical rates fetch failed for \(pair): \(error)")
            return []
        }
    }
}
