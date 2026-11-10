import Foundation
import SwiftUI

// MARK: - Supported Languages
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case french = "fr"
    
    var id: String { rawValue }
    
    var displayName: String {
        switch self {
        case .english: return "English"
        case .french: return "Français"
        }
    }
}

// MARK: - Language Manager
class LanguageManager: ObservableObject {
    static let shared = LanguageManager()
    
    private let languageKey = "app_language"
    
    /// A refresh ID that changes when language changes, forcing view updates
    @Published var refreshID = UUID()
    
    @Published var currentLanguage: AppLanguage {
        didSet {
            UserDefaults.standard.set(currentLanguage.rawValue, forKey: languageKey)
            // Update the bundle
            _currentBundle = nil
            // Force complete UI refresh
            refreshID = UUID()
        }
    }
    
    private var _currentBundle: Bundle?
    
    var bundle: Bundle {
        if let bundle = _currentBundle {
            return bundle
        }
        if let path = Bundle.main.path(forResource: currentLanguage.rawValue, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            _currentBundle = bundle
            return bundle
        }
        return Bundle.main
    }
    
    private init() {
        // Check if user has previously set a language
        if let savedLanguage = UserDefaults.standard.string(forKey: languageKey),
           let language = AppLanguage(rawValue: savedLanguage) {
            self.currentLanguage = language
        } else {
            // First launch: detect device locale
            let deviceLanguage = Locale.current.language.languageCode?.identifier ?? "en"
            
            if deviceLanguage == "fr" {
                self.currentLanguage = .french
            } else {
                // Default to English for any other language
                self.currentLanguage = .english
            }
            
            // Save the initial choice
            UserDefaults.standard.set(currentLanguage.rawValue, forKey: languageKey)
        }
    }
    
    /// Get localized string for the current language
    func localized(_ key: String) -> String {
        #if os(macOS)
        // iOS-only copy changes (sentence case, shorter French) keep the previous macOS text.
        let macKey = key + ".macos"
        let macValue = bundle.localizedString(forKey: macKey, value: nil, table: nil)
        if macValue != macKey { return macValue }
        #endif
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }
}

// MARK: - Localization Helper using LanguageManager
struct L10n {
    private static var manager: LanguageManager { LanguageManager.shared }
    
    // General
    static var appName: String { manager.localized("app.name") }
    static var appTagline: String { manager.localized("app.tagline") }
    static var generalComparisonPeriod: String { manager.localized("general.comparisonPeriod") }
    static var generalCancel: String { manager.localized("general.cancel") }
    static var generalSave: String { manager.localized("general.save") }
    static var generalDelete: String { manager.localized("general.delete") }
    static var generalEdit: String { manager.localized("general.edit") }
    static var generalAdd: String { manager.localized("general.add") }
    static var generalDone: String { manager.localized("general.done") }
    static var generalOk: String { manager.localized("general.ok") }
    static var generalError: String { manager.localized("general.error") }
    static var generalLoading: String { manager.localized("general.loading") }
    static var generalNoData: String { manager.localized("general.noData") }
    static var generalOverview: String { manager.localized("general.overview") }
    static var generalManage: String { manager.localized("general.manage") }
    static var generalData: String { manager.localized("general.data") }
    static var generalTotal: String { manager.localized("general.total") }
    static var generalSubtotal: String { manager.localized("general.subtotal") }
    static var generalGrandTotal: String { manager.localized("general.grandTotal") }
    static var generalPerformance: String { manager.localized("general.performance") }
    static var generalNA: String { manager.localized("general.na") }
    static var generalNa: String { manager.localized("general.na") }
    static var generalBuild: String { manager.localized("general.build") }
    static var changeGain: String { manager.localized("change.gain") }
    static var changeLoss: String { manager.localized("change.loss") }
    static var changeNone: String { manager.localized("change.none") }
    
    // Navigation
    static var navDashboard: String { manager.localized("nav.dashboard") }
    static var navInstruments: String { manager.localized("nav.instruments") }
    static var navAccounts: String { manager.localized("nav.accounts") }
    static var navReports: String { manager.localized("nav.reports") }
    static var navSettings: String { manager.localized("nav.settings") }
    static var navQuadrantReport: String { manager.localized("nav.quadrantReport") }
    static var navAllHoldings: String { manager.localized("nav.allHoldings") }
    static var navQuadrants: String { manager.localized("nav.quadrants") }
    static var navBankAccounts: String { manager.localized("nav.bankAccounts") }
    static var navHoldings: String { manager.localized("nav.holdings") }
    static var navPriceHistory: String { manager.localized("nav.priceHistory") }
    static var navPriceGraph: String { manager.localized("nav.priceGraph") }
    
    // Periods
    static var period1Day: String { manager.localized("period.1day") }
    static var period1Week: String { manager.localized("period.1week") }
    static var period1Month: String { manager.localized("period.1month") }
    static var period3Months: String { manager.localized("period.3months") }
    static var period6Months: String { manager.localized("period.6months") }
    static var period1Year: String { manager.localized("period.1year") }
    static var periodYearToDate: String { manager.localized("period.yearToDate") }
    static var periodAll: String { manager.localized("period.all") }
    static var periodShort1Day: String { manager.localized("period.short.1day") }
    static var periodShort1Week: String { manager.localized("period.short.1week") }
    static var periodShort1Month: String { manager.localized("period.short.1month") }
    static var periodShort3Months: String { manager.localized("period.short.3months") }
    static var periodShort6Months: String { manager.localized("period.short.6months") }
    static var periodShort1Year: String { manager.localized("period.short.1year") }
    static var periodShortYearToDate: String { manager.localized("period.short.yearToDate") }
    static var periodShortAll: String { manager.localized("period.short.all") }
    
    // Dashboard
    static var dashboardPortfolioSummary: String { manager.localized("dashboard.portfolioSummary") }
    static var dashboardPortfolioTrend: String { manager.localized("dashboard.portfolioTrend") }
    static var dashboardPortfolioValue: String { manager.localized("dashboard.portfolioValue") }
    static var dashboardPortfolioValueGold: String { manager.localized("dashboard.portfolioValueGold") }
    static var dashboardQuadrantAllocation: String { manager.localized("dashboard.quadrantAllocation") }
    static var dashboardAccountAllocation: String { manager.localized("dashboard.accountAllocation") }
    static var dashboardNoHoldings: String { manager.localized("dashboard.noHoldings") }
    static var dashboardNoHistoricalData: String { manager.localized("dashboard.noHistoricalData") }
    static var dashboardComparisonPeriod: String { manager.localized("dashboard.comparisonPeriod") }
    static var dashboardViewMode: String { manager.localized("dashboard.viewMode") }
    static var dashboardQuadrants: String { manager.localized("dashboard.quadrants") }
    static var dashboardHoldings: String { manager.localized("dashboard.holdings") }
    static var dashboardAccounts: String { manager.localized("dashboard.accounts") }
    static var dashboardTotalPortfolioValue: String { manager.localized("dashboard.totalPortfolioValue") }
    static var dashboardNoAccountsWithData: String { manager.localized("dashboard.noAccountsWithData") }
    static var dashboardNoDataAvailable: String { manager.localized("dashboard.noDataAvailable") }
    static var dashboardDataFresh: String { manager.localized("dashboard.dataFresh") }
    static var dashboardDataStale: String { manager.localized("dashboard.dataStale") }
    static var dashboardNoRefreshYet: String { manager.localized("dashboard.noRefreshYet") }
    static var dashboardHideValues: String { manager.localized("dashboard.hideValues") }

    // Walkthrough
    static var walkthroughTitle: String { manager.localized("walkthrough.title") }
    static var walkthroughSkip: String { manager.localized("walkthrough.skip") }
    static var walkthroughNext: String { manager.localized("walkthrough.next") }
    static var walkthroughBack: String { manager.localized("walkthrough.back") }
    static var walkthroughStartUsingApp: String { manager.localized("walkthrough.startUsingApp") }
    static var walkthroughDoNotShowAgain: String { manager.localized("walkthrough.doNotShowAgain") }
    static var walkthroughPageDashboardTitle: String { manager.localized("walkthrough.page.dashboard.title") }
    static var walkthroughPageDashboardMessage: String { manager.localized("walkthrough.page.dashboard.message") }
    static var walkthroughPageBankAccountTitle: String { manager.localized("walkthrough.page.bankAccount.title") }
    static var walkthroughPageBankAccountMessage: String { manager.localized("walkthrough.page.bankAccount.message") }
    static var walkthroughPageQuadrantsTitle: String { manager.localized("walkthrough.page.quadrants.title") }
    static var walkthroughPageQuadrantsMessage: String { manager.localized("walkthrough.page.quadrants.message") }
    static var walkthroughPageInstrumentsTitle: String { manager.localized("walkthrough.page.instruments.title") }
    static var walkthroughPageInstrumentsMessage: String { manager.localized("walkthrough.page.instruments.message") }
    static var walkthroughPageHoldingsTitle: String { manager.localized("walkthrough.page.holdings.title") }
    static var walkthroughPageHoldingsMessage: String { manager.localized("walkthrough.page.holdings.message") }
    static var walkthroughPageRefreshTitle: String { manager.localized("walkthrough.page.refresh.title") }
    static var walkthroughPageRefreshMessage: String { manager.localized("walkthrough.page.refresh.message") }
    static var walkthroughPagePrivacyTitle: String { manager.localized("walkthrough.page.privacy.title") }
    static var walkthroughPagePrivacyMessage: String { manager.localized("walkthrough.page.privacy.message") }
    
    // Portfolio Summary
    static var summaryGold: String { manager.localized("summary.gold") }
    static var summaryFrom: String { manager.localized("summary.from") }
    static var summaryOz: String { manager.localized("summary.oz") }
    static var summaryTotalEur: String { manager.localized("summary.totalEur") }
    static var summaryLastUpdate: String { manager.localized("summary.lastUpdate") }
    
    // Instruments
    static var instrumentsTitle: String { manager.localized("instruments.title") }
    static var instrumentsQuadrants: String { manager.localized("instruments.quadrants") }
    static var instrumentsUnassigned: String { manager.localized("instruments.unassigned") }
    static var instrumentsAddInstrument: String { manager.localized("instruments.addInstrument") }
    static var instrumentsEditInstrument: String { manager.localized("instruments.editInstrument") }
    static var instrumentsIsinHint: String { manager.localized("instruments.isinHint") }
    static var instrumentsRemoveFromQuadrant: String { manager.localized("instruments.removeFromQuadrant") }
    static var instrumentsAssignToQuadrant: String { manager.localized("instruments.assignToQuadrant") }
    static var instrumentsDeleteInstrument: String { manager.localized("instruments.deleteInstrument") }
    static var instrumentsNoQuadrantsAvailable: String { manager.localized("instruments.noQuadrantsAvailable") }
    static var instrumentsPriceDetails: String { manager.localized("instruments.priceDetails") }
    static var instrumentsCurrentPrice: String { manager.localized("instruments.currentPrice") }
    static var instrumentsValidateTicker: String { manager.localized("instruments.validateTicker") }
    static var instrumentsCurrency: String { manager.localized("instruments.currency") }
    static func instrumentsCount(_ count: Int) -> String {
        String(format: manager.localized("instruments.count"), count)
    }
    
    // Accounts
    static var accountsTitle: String { manager.localized("accounts.title") }
    static var accountsAddAccount: String { manager.localized("accounts.addAccount") }
    static var accountsNoAccounts: String { manager.localized("accounts.noAccounts") }
    static var accountsOtherAccounts: String { manager.localized("accounts.otherAccounts") }
    static var accountsNoBankAccounts: String { manager.localized("accounts.noBankAccounts") }
    static var accountsAddBankAccountFirst: String { manager.localized("accounts.addBankAccountFirst") }
    static var accountsAddInstrumentFirst: String { manager.localized("accounts.addInstrumentFirst") }
    static var accountsSelectAccount: String { manager.localized("accounts.selectAccount") }
    static var accountsSelectAnAccount: String { manager.localized("accounts.selectAnAccount") }
    static var accountsNoHoldingsInAccount: String { manager.localized("accounts.noHoldingsInAccount") }
    static var accountsNoHoldingsYet: String { manager.localized("accounts.noHoldingsYet") }
    static var accountsTapToAddHolding: String { manager.localized("accounts.tapToAddHolding") }
    static var accountsAcrossAllAccounts: String { manager.localized("accounts.acrossAllAccounts") }
    static func accountsHoldingsCount(_ count: Int) -> String {
        String(format: manager.localized("accounts.holdingsCount"), count)
    }
    static func accountsBankAccountsCount(_ count: Int) -> String {
        String(format: manager.localized("accounts.bankAccountsCount"), count)
    }
    static func accountsHoldingsCountTitle(_ count: Int) -> String {
        String(format: manager.localized("accounts.holdingsCountTitle"), count)
    }
    
    // Holdings
    static var holdingsAddHolding: String { manager.localized("holdings.addHolding") }
    static var holdingsEditHolding: String { manager.localized("holdings.editHolding") }
    static var holdingsSelectInstrument: String { manager.localized("holdings.selectInstrument") }
    static var holdingsSelectAnInstrument: String { manager.localized("holdings.selectAnInstrument") }
    static var holdingsSelectAnInstrumentGraph: String { manager.localized("holdings.selectAnInstrumentGraph") }
    static var holdingsPurchaseDetails: String { manager.localized("holdings.purchaseDetails") }
    static var holdingsPurchaseDetailsHint: String { manager.localized("holdings.purchaseDetailsHint") }
    static var holdingsInstrument: String { manager.localized("holdings.instrument") }
    static var holdingsValue: String { manager.localized("holdings.value") }
    static var holdingsChange: String { manager.localized("holdings.change") }
    static var holdingsQty: String { manager.localized("holdings.qty") }
    static var holdingsNoHoldings: String { manager.localized("holdings.noHoldings") }
    static var holdingsSearchPlaceholder: String { manager.localized("holdings.searchPlaceholder") }
    static var holdingsAllAccounts: String { manager.localized("holdings.allAccounts") }
    static var holdingsFilter: String { manager.localized("holdings.filter") }
    static var holdingsSort: String { manager.localized("holdings.sort") }
    static var holdingsFilterAll: String { manager.localized("holdings.filterAll") }
    static var holdingsFilterGains: String { manager.localized("holdings.filterGains") }
    static var holdingsFilterLosses: String { manager.localized("holdings.filterLosses") }
    static var holdingsFilterMissingPrice: String { manager.localized("holdings.filterMissingPrice") }
    static var holdingsSortAccount: String { manager.localized("holdings.sortAccount") }
    static var holdingsSortValueHigh: String { manager.localized("holdings.sortValueHigh") }
    static var holdingsSortValueLow: String { manager.localized("holdings.sortValueLow") }
    static var holdingsSortPerformanceHigh: String { manager.localized("holdings.sortPerformanceHigh") }
    static var holdingsSortPerformanceLow: String { manager.localized("holdings.sortPerformanceLow") }
    static var holdingsSortName: String { manager.localized("holdings.sortName") }
    static var holdingsWeight: String { manager.localized("holdings.weight") }
    static var holdingsNoMatches: String { manager.localized("holdings.noMatches") }
    static var holdingsAdjustFilters: String { manager.localized("holdings.adjustFilters") }
    static func holdingsQuantityUnits(_ quantity: String) -> String {
        String(format: manager.localized("holdings.quantityUnits"), quantity)
    }
    static func holdingsShowingCount(_ visible: Int, _ total: Int) -> String {
        String(format: manager.localized("holdings.showingCount"), visible, total)
    }
    static func holdingsWeightValue(_ weight: String) -> String {
        String(format: manager.localized("holdings.weightValue"), weight)
    }
    static var holdingsTransactions: String { manager.localized("holdings.transactions") }
    static var holdingsAddTransaction: String { manager.localized("holdings.addTransaction") }
    static var holdingsBuy: String { manager.localized("holdings.buy") }
    static var holdingsSell: String { manager.localized("holdings.sell") }
    static var holdingsAdjustment: String { manager.localized("holdings.adjustment") }
    static var holdingsOpening: String { manager.localized("holdings.opening") }
    static var holdingsUnitPrice: String { manager.localized("holdings.unitPrice") }
    static var holdingsFees: String { manager.localized("holdings.fees") }
    static var holdingsNote: String { manager.localized("holdings.note") }
    static var holdingsAverageCost: String { manager.localized("holdings.averageCost") }
    static var holdingsUnrealizedPnL: String { manager.localized("holdings.unrealizedPnL") }
    static var holdingsRealizedPnL: String { manager.localized("holdings.realizedPnL") }
    static var holdingsClosePosition: String { manager.localized("holdings.closePosition") }
    static var holdingsCloseConfirmation: String { manager.localized("holdings.closeConfirmation") }
    static var holdingsAdjustmentDirection: String { manager.localized("holdings.adjustmentDirection") }
    static var holdingsIncrease: String { manager.localized("holdings.increase") }
    static var holdingsDecrease: String { manager.localized("holdings.decrease") }
    static var holdingsDeleteWithHistory: String { manager.localized("holdings.deleteWithHistory") }
    static var holdingsDeleteHistoryConfirmation: String { manager.localized("holdings.deleteHistoryConfirmation") }
    static var holdingsNoTransactions: String { manager.localized("holdings.noTransactions") }
    static var ledgerInvalidQuantity: String { manager.localized("ledger.invalidQuantity") }
    static var ledgerFutureDate: String { manager.localized("ledger.futureDate") }
    static var ledgerInvalidOperation: String { manager.localized("ledger.invalidOperation") }
    static func ledgerInsufficientQuantity(_ available: Double) -> String {
        String(format: manager.localized("ledger.insufficientQuantity"), available)
    }
    
    // Quadrants
    static var quadrantsAddQuadrant: String { manager.localized("quadrants.addQuadrant") }
    static var quadrantsName: String { manager.localized("quadrants.name") }
    static var quadrantsQuadrantDetails: String { manager.localized("quadrants.quadrantDetails") }
    static var quadrantsQuadrantAssignment: String { manager.localized("quadrants.quadrantAssignment") }
    static var quadrantsDetailsHint: String { manager.localized("quadrants.quadrantDetailsHint") }
    static var quadrantsAssignmentHint: String { manager.localized("quadrants.quadrantAssignmentHint") }
    static var quadrantsCategorizeHint: String { manager.localized("quadrants.categorizeHint") }
    static func quadrantsCount(_ count: Int) -> String {
        String(format: manager.localized("quadrants.quadrantsCount"), count)
    }
    
    // Reports
    static var reportsDate: String { manager.localized("reports.date") }
    static var reportsQuadrantReport: String { manager.localized("reports.quadrantReport") }
    static var reportsComparisonPeriod: String { manager.localized("reports.comparisonPeriod") }
    static var reportsNoHoldingsToDisplay: String { manager.localized("reports.noHoldingsToDisplay") }
    static var reportsAddInstrumentsHint: String { manager.localized("reports.addInstrumentsHint") }
    static var reportsNoPriceHistoryAvailable: String { manager.localized("reports.noPriceHistoryAvailable") }
    static var reportsClickToAddPrice: String { manager.localized("reports.clickToAddPrice") }
    static var reportsNoPriceDataForPeriod: String { manager.localized("reports.noPriceDataForPeriod") }
    static func reportsVs(_ date: String) -> String {
        String(format: manager.localized("reports.vs"), date)
    }
    static func reportsAsOf(_ date: String) -> String {
        String(format: manager.localized("reports.asOf"), date)
    }
    static func reportsDeleteConfirmation(_ date: String) -> String {
        String(format: manager.localized("reports.deleteConfirmation"), date)
    }
    
    // Stats
    static var statsBestPerformer: String { manager.localized("stats.bestPerformer") }
    static var statsWorstPerformer: String { manager.localized("stats.worstPerformer") }
    static var statsLargestPosition: String { manager.localized("stats.largestPosition") }
    static var statsTotalHoldings: String { manager.localized("stats.totalHoldings") }
    // Settings
    static var settingsTitle: String { manager.localized("settings.title") }
    static var settingsDisplay: String { manager.localized("settings.display") }
    static var settingsDemoMode: String { manager.localized("settings.demoMode") }
    static var settingsDemoModeDescription: String { manager.localized("settings.demoModeDescription") }
    static var settingsDemoModeEnable: String { manager.localized("settings.demoModeEnable") }
    static var settingsDemoModeActive: String { manager.localized("settings.demoModeActive") }
    static var settingsDemoModeRandomize: String { manager.localized("settings.demoModeRandomize") }
    static var settingsLanguage: String { manager.localized("settings.language") }
    static var settingsLanguageDescription: String { manager.localized("settings.languageDescription") }
    static var settingsEnglish: String { manager.localized("settings.english") }
    static var settingsFrench: String { manager.localized("settings.french") }
    static var settingsDataManagement: String { manager.localized("settings.dataManagement") }
    static var settingsUpdatePrices: String { manager.localized("settings.updatePrices") }
    static var settingsBackfillData: String { manager.localized("settings.backfillData") }
    static var settingsAbout: String { manager.localized("settings.about") }
    static var settingsVersion: String { manager.localized("settings.version") }
    static var settingsGeneral: String { manager.localized("settings.general") }
    static var settingsDatabase: String { manager.localized("settings.database") }
    static var settingsBackground: String { manager.localized("settings.background") }
    static var settingsImportExportHint: String { manager.localized("settings.importExportHint") }
    static var settingsImportExportPathHint: String { manager.localized("settings.importExportPathHint") }
    static var settingsPath: String { manager.localized("settings.path") }
    static var settingsStatistics: String { manager.localized("settings.statistics") }
    static var settingsAccountsHint: String { manager.localized("settings.accountsHint") }
    static var settingsImportDatabase: String { manager.localized("settings.importDatabase") }
    static var settingsExportDatabase: String { manager.localized("settings.exportDatabase") }
    static var settingsDatabaseImportExport: String { manager.localized("settings.databaseImportExport") }
    static var settingsOpenInFinder: String { manager.localized("settings.openInFinder") }
    static var settingsPrivacyMode: String { manager.localized("settings.privacyMode") }
    static var settingsBackgroundRefresh: String { manager.localized("settings.backgroundRefresh") }
    static var settingsBackgroundRefreshInterval: String { manager.localized("settings.backgroundRefreshInterval") }
    static var settingsLastRefresh: String { manager.localized("settings.lastRefresh") }
    static var settingsNextRefresh: String { manager.localized("settings.nextRefresh") }
    static var settingsNextRefreshDue: String { manager.localized("settings.nextRefreshDue") }
    static var settingsBackgroundRefreshStatus: String { manager.localized("settings.backgroundRefreshStatus") }
    static var settingsBackgroundRefreshAvailable: String { manager.localized("settings.backgroundRefreshAvailable") }
    static var settingsBackgroundRefreshDenied: String { manager.localized("settings.backgroundRefreshDenied") }
    static var settingsBackgroundRefreshRestricted: String { manager.localized("settings.backgroundRefreshRestricted") }
    static var settingsBackgroundUpdates: String { manager.localized("settings.backgroundUpdates") }
    static var settingsBackgroundUpdatesDescription: String { manager.localized("settings.backgroundUpdatesDescription") }
    static var settingsBackgroundRefreshLowPower: String { manager.localized("settings.backgroundRefreshLowPower") }
    static var settingsBackgroundLastRun: String { manager.localized("settings.backgroundLastRun") }
    static var settingsBackgroundRunComplete: String { manager.localized("settings.backgroundRunComplete") }
    static var settingsBackgroundRunPartial: String { manager.localized("settings.backgroundRunPartial") }
    static var settingsBackgroundRunExpired: String { manager.localized("settings.backgroundRunExpired") }
    static var settingsBackgroundUpdatesLimits: String { manager.localized("settings.backgroundUpdatesLimits") }
    static var settingsBackgroundRefreshOffHint: String { manager.localized("settings.backgroundRefreshOffHint") }
    static var settingsOpenSystemSettings: String { manager.localized("settings.openSystemSettings") }
    static var dashboardHeroGoldHint: String { manager.localized("dashboard.heroGoldHint") }
    static var settingsAutomaticUpdates: String { manager.localized("settings.automaticUpdates") }
    static var settingsAutomaticUpdatesDescription: String { manager.localized("settings.automaticUpdatesDescription") }
    static var settingsStatusActive: String { manager.localized("settings.statusActive") }
    static var settingsStatusInstalledNotRunning: String { manager.localized("settings.statusInstalledNotRunning") }
    static var settingsStatusNotInstalled: String { manager.localized("settings.statusNotInstalled") }
    static func settingsLoginItemRegistrationFailed(_ detail: String) -> String {
        String(format: manager.localized("settings.loginItemRegistrationFailed"), detail)
    }
    static var settingsLoginItemRequiresApproval: String { manager.localized("settings.loginItemRequiresApproval") }
    static var settingsOpenLoginItemsSettings: String { manager.localized("settings.openLoginItemsSettings") }
    static var settingsEnable: String { manager.localized("settings.enable") }
    static var settingsDisable: String { manager.localized("settings.disable") }
    static var settingsRunNow: String { manager.localized("settings.runNow") }
    static var settingsRefreshStatus: String { manager.localized("settings.refreshStatus") }
    static var settingsRecentActivity: String { manager.localized("settings.recentActivity") }
    static var settingsOpenLogsFolder: String { manager.localized("settings.openLogsFolder") }
    static var settingsNoLogsAvailable: String { manager.localized("settings.noLogsAvailable") }
    static var settingsLogsDescription: String { manager.localized("settings.logsDescription") }
    static var settingsUpdatePricesDescription: String { manager.localized("settings.updatePricesDescription") }
    static var settingsStorageLogs: String { manager.localized("settings.storageLogs") }
    static var settingsStorageLogsDescription: String { manager.localized("settings.storageLogsDescription") }
    static var settingsDatabaseStoredLocally: String { manager.localized("settings.databaseStoredLocally") }
    static var settingsBackupToICloudNow: String { manager.localized("settings.backupToICloudNow") }
    static var settingsBackup: String { manager.localized("settings.backup") }
    static var settingsBackupCompleted: String { manager.localized("settings.backupCompleted") }
    static var settingsDatabaseImport: String { manager.localized("settings.databaseImport") }
    static var settingsCannotAccessSelectedFile: String { manager.localized("settings.cannotAccessSelectedFile") }
    static var settingsImportSucceededRestart: String { manager.localized("settings.importSucceededRestart") }
    static func settingsImportFailed(_ detail: String) -> String {
        String(format: manager.localized("settings.importFailed"), detail)
    }
    static var settingsDontAskAgain: String { manager.localized("settings.dontAskAgain") }
    static var settingsNotNow: String { manager.localized("settings.notNow") }
    static var settingsInAppTimerActive: String { manager.localized("settings.inAppTimerActive") }
    static func settingsDefaultInterval(_ interval: String) -> String {
        String(format: manager.localized("settings.defaultInterval"), interval)
    }
    static var settingsLogs: String { manager.localized("settings.logs") }
    static var settingsClear: String { manager.localized("settings.clear") }
    static var settingsBackgroundRefreshLogs: String { manager.localized("settings.backgroundRefreshLogs") }
    static var settingsAccountDetails: String { manager.localized("settings.accountDetails") }
    static var settingsAccountDetailsHint: String { manager.localized("settings.accountDetailsHint") }
    
    static func statusUpdatingProgress(_ current: Int, _ total: Int) -> String {
        String(format: manager.localized("status.updatingProgress"), current, total)
    }
    static var statusUpdatingExchangeRates: String { manager.localized("status.updatingExchangeRates") }
    static var statusUpdateComplete: String { manager.localized("status.updateComplete") }
    static func statusBackfillingProgress(_ current: Int, _ total: Int, _ name: String) -> String {
        String(format: manager.localized("status.backfillingProgress"), current, total, name)
    }
    static var statusBackfillingExchangeRates: String { manager.localized("status.backfillingExchangeRates") }
    static var statusBackfillComplete: String { manager.localized("status.backfillComplete") }
    static func statusBackfillingInstrument(_ name: String) -> String {
        String(format: manager.localized("status.backfillingInstrument"), name)
    }
    static func statusFetchingData(_ isin: String) -> String {
        String(format: manager.localized("status.fetchingData"), isin)
    }
    static func statusAddedInstrument(_ name: String) -> String {
        String(format: manager.localized("status.addedInstrument"), name)
    }
    static func errorCouldNotFindData(_ isin: String) -> String {
        String(format: manager.localized("error.couldNotFindData"), isin)
    }
    static func errorCouldNotFindDataISINLength(_ identifier: String, _ suffix: String, _ count: Int) -> String {
        String(format: manager.localized("error.couldNotFindDataISINLength"), identifier, suffix, count)
    }
    static var errorQuadrantNameRequired: String { manager.localized("error.quadrantNameRequired") }
    static func errorQuadrantAlreadyExists(_ name: String) -> String {
        String(format: manager.localized("error.quadrantAlreadyExists"), name)
    }
    static var errorBankAccountNamesRequired: String { manager.localized("error.bankAccountNamesRequired") }
    static func errorAccountAlreadyExists(_ bank: String, _ account: String) -> String {
        String(format: manager.localized("error.accountAlreadyExists"), bank, account)
    }
    
    static var accountsAccountName: String { manager.localized("accounts.accountName") }
    static var accountsBankName: String { manager.localized("accounts.bankName") }
    static var holdingsQuantity: String { manager.localized("holdings.quantity") }
    static var instrumentsIsin: String { manager.localized("instruments.isin") }
    static var instrumentsName: String { manager.localized("instruments.name") }
    static var instrumentsTicker: String { manager.localized("instruments.ticker") }
    static var instrumentsQuadrant: String { manager.localized("instruments.quadrant") }
    static func chartDataPoints(_ count: Int) -> String {
        String(format: manager.localized("chart.dataPoints"), count)
    }
    static var tooltipBackfillHistoricalData: String { manager.localized("tooltip.backfillHistoricalData") }
    
    // Actions
    static var actionUpdatePrices: String { manager.localized("action.updatePrices") }
    static var actionUpdateAllPrices: String { manager.localized("action.updateAllPrices") }
    static var actionBackfill1Year: String { manager.localized("action.backfill1Year") }
    static var actionBackfill2Years: String { manager.localized("action.backfill2Years") }
    static var actionBackfill5Years: String { manager.localized("action.backfill5Years") }
    static var actionBackfill1Month: String { manager.localized("action.backfill1Month") }
    static var actionBackfillHistorical1Year: String { manager.localized("action.backfillHistorical1Year") }
    static var actionBackfillHistorical2Years: String { manager.localized("action.backfillHistorical2Years") }
    static var actionBackfillHistorical5Years: String { manager.localized("action.backfillHistorical5Years") }
    static var actionAddPrice: String { manager.localized("action.addPrice") }
    static var actionEditPrice: String { manager.localized("action.editPrice") }
    
    // Chart
    static var chartNoGoldPriceData: String { manager.localized("chart.noGoldPriceData") }
    static var chartClickToToggle: String { manager.localized("chart.clickToToggle") }
    static var chartNoPriceHistory: String { manager.localized("chart.noPriceHistory") }
    static var chartPortfolioLabel: String { manager.localized("chart.portfolioLabel") }
    static var chartSp500Comparison: String { manager.localized("chart.sp500Comparison") }
    static var chartGoldComparison: String { manager.localized("chart.goldComparison") }
    static var chartMsciWorldComparison: String { manager.localized("chart.msciWorldComparison") }
    static var chartMovingAverages: String { manager.localized("chart.movingAverages") }
    static var chartCompareTo: String { manager.localized("chart.compareTo") }
    static var chartCompareIndices: String { manager.localized("chart.compareIndices") }
    static var chartCompareQuadrants: String { manager.localized("chart.compareQuadrants") }
    static var goldOilTitle: String { manager.localized("goldOil.title") }
    static var goldOilSubtitle: String { manager.localized("goldOil.subtitle") }
    static var goldOilOpenChart: String { manager.localized("goldOil.openChart") }
    static var chartMovingAverage30d: String { manager.localized("chart.movingAverage30d") }
    static var chartMovingAverage200d: String { manager.localized("chart.movingAverage200d") }
    static var chartMovingAverage7y: String { manager.localized("chart.movingAverage7y") }
    static var chartInsufficientHistory: String { manager.localized("chart.insufficientHistory") }
    static var chartDownloadLongHistory: String { manager.localized("chart.downloadLongHistory") }
    static var chartShowDetailedChart: String { manager.localized("chart.showDetailedChart") }
    static var chartInvestedCapital: String { manager.localized("chart.investedCapital") }
    static var chartValueView: String { manager.localized("chart.valueView") }
    static var chartPercentView: String { manager.localized("chart.percentView") }
    static var chartDateAxis: String { manager.localized("chart.dateAxis") }
    static func chartMoreItems(_ count: Int) -> String {
        String(format: manager.localized("chart.moreItems"), count)
    }
    // Privacy
    static var privacyHidden: String { manager.localized("privacy.hidden") }
    static var privacyHiddenLong: String { manager.localized("privacy.hiddenLong") }
    
    // Tooltips
    static var tooltipUpdateAllPrices: String { manager.localized("tooltip.updateAllPrices") }
    static var tooltipAddPrice: String { manager.localized("tooltip.addPrice") }
    static var tooltipEdit: String { manager.localized("tooltip.edit") }
    static var tooltipDelete: String { manager.localized("tooltip.delete") }
    
    // Refresh Result
    static var refreshSuccess: String { manager.localized("refresh.success") }
    static var refreshPartial: String { manager.localized("refresh.partial") }
    static var refreshFailed: String { manager.localized("refresh.failed") }
    static var refreshFailedInstruments: String { manager.localized("refresh.failedInstruments") }
    static var refreshDebugReasons: String { manager.localized("refresh.debugReasons") }
    static func refreshSuccessDetail(_ count: Int) -> String {
        String(format: manager.localized("refresh.successDetail"), count)
    }
    static func refreshResultDetail(_ success: Int, _ total: Int) -> String {
        String(format: manager.localized("refresh.resultDetail"), success, total)
    }
    
    // Lock (macOS)
    static var lockUnlockButton: String { manager.localized("lock.unlockButton") }
    static var lockReason: String { manager.localized("lock.reason") }
    static var lockUnavailable: String { manager.localized("lock.unavailable") }
    static var settingsTouchIDProtection: String { manager.localized("settings.touchIDProtection") }
    static var settingsTouchIDProtectionDescription: String { manager.localized("settings.touchIDProtectionDescription") }
    static var settingsTouchIDProtectionEnable: String { manager.localized("settings.touchIDProtectionEnable") }
    
    // Errors
    static var errorFetchFailed: String { manager.localized("error.fetchFailed") }
    static var errorSaveFailed: String { manager.localized("error.saveFailed") }
    static var errorDeleteFailed: String { manager.localized("error.deleteFailed") }
}

// MARK: - Portfolio experience
extension L10n {
    static var designOverview: String { manager.localized("design.overview") }
    static var designAllocation: String { manager.localized("design.allocation") }
    static var designCategories: String { manager.localized("design.categories") }
    static var designCategory: String { manager.localized("design.category") }
    static var designValuesHidden: String { manager.localized("design.valuesHidden") }
    static var designShowToEdit: String { manager.localized("design.showToEdit") }
    static var designHideValues: String { manager.localized("design.hideValues") }
    static var designShowValues: String { manager.localized("design.showValues") }
    static var designWelcomeTitle: String { manager.localized("design.welcomeTitle") }
    static var designWelcomeMessage: String { manager.localized("design.welcomeMessage") }
    static var designFirstHolding: String { manager.localized("design.firstHolding") }
    static var designRestoreBackup: String { manager.localized("design.restoreBackup") }
    static var designStoredLocally: String { manager.localized("design.storedLocally") }
    static var designYourHoldings: String { manager.localized("design.yourHoldings") }
    static var designSeeAll: String { manager.localized("design.seeAll") }
    static var designInvestmentReturn: String { manager.localized("design.investmentReturn") }
    static var designGain: String { manager.localized("design.gain") }
    static var designReturnExplanation: String { manager.localized("design.returnExplanation") }
    static var designReturnAdjusted: String { manager.localized("design.returnAdjusted") }
    static var designValueChange: String { manager.localized("design.valueChange") }
    static var designCompare: String { manager.localized("design.compare") }
    static var designExpandChart: String { manager.localized("design.expandChart") }
    static var designPeriod: String { manager.localized("design.period") }
    static var designPriceAsOf: String { manager.localized("design.priceAsOf") }
    static var designLastChecked: String { manager.localized("design.lastChecked") }
    static var designUnavailablePrices: String { manager.localized("design.unavailablePrices") }
    static var designReviewPrices: String { manager.localized("design.reviewPrices") }
    static var designNoHistoryAction: String { manager.localized("design.noHistoryAction") }
    static var designDownloadHistory: String { manager.localized("design.downloadHistory") }
    static var designManageInstruments: String { manager.localized("design.manageInstruments") }
    static var designManageAccounts: String { manager.localized("design.manageAccounts") }
    static var designManageCategories: String { manager.localized("design.manageCategories") }
    static var designGroupByAccount: String { manager.localized("design.groupByAccount") }
    static var designResetFilters: String { manager.localized("design.resetFilters") }
    static var designQuoteUnavailable: String { manager.localized("design.quoteUnavailable") }
    static var designNoAllocation: String { manager.localized("design.noAllocation") }
    static var designBuyMore: String { manager.localized("design.buyMore") }
    static var designSetBalance: String { manager.localized("design.setBalance") }
    static var designNewBalance: String { manager.localized("design.newBalance") }
    static var designBuyExplanation: String { manager.localized("design.buyExplanation") }
    static var designBalanceExplanation: String { manager.localized("design.balanceExplanation") }
    static var designTransactionDate: String { manager.localized("design.transactionDate") }
    static var designOptionalPrice: String { manager.localized("design.optionalPrice") }
    static var designOptionalPriceHint: String { manager.localized("design.optionalPriceHint") }
    static var designInvalidNumber: String { manager.localized("design.invalidNumber") }
    static var designSaving: String { manager.localized("design.saving") }
    static var designNewAccount: String { manager.localized("design.newAccount") }
    static var designNewInstrument: String { manager.localized("design.newInstrument") }
    static var designIdentifier: String { manager.localized("design.identifier") }
    static var designIdentifierHint: String { manager.localized("design.identifierHint") }
    static var designLookUp: String { manager.localized("design.lookUp") }
    static var designConfirmInstrument: String { manager.localized("design.confirmInstrument") }
    static var designManualInstrument: String { manager.localized("design.manualInstrument") }
    static var designLookupFailed: String { manager.localized("design.lookupFailed") }
    static var designInstrumentSearch: String { manager.localized("design.instrumentSearch") }
    static var designNoInstruments: String { manager.localized("design.noInstruments") }
    static var designDeleteInstrumentWarning: String { manager.localized("design.deleteInstrumentWarning") }
    static var designDeleteAccountWarning: String { manager.localized("design.deleteAccountWarning") }
    static var designDeleteTransactionWarning: String { manager.localized("design.deleteTransactionWarning") }
    static var designPrivacySecurity: String { manager.localized("design.privacySecurity") }
    static var designBackupRestore: String { manager.localized("design.backupRestore") }
    static var designAppearanceLanguage: String { manager.localized("design.appearanceLanguage") }
    static var designAdvanced: String { manager.localized("design.advanced") }
    static var designAppLock: String { manager.localized("design.appLock") }
    static var designAppLockDescription: String { manager.localized("design.appLockDescription") }
    static var designUnlock: String { manager.localized("design.unlock") }
    static var designExportBackup: String { manager.localized("design.exportBackup") }
    static var designRestoreWarning: String { manager.localized("design.restoreWarning") }
    static var designRestoreConfirm: String { manager.localized("design.restoreConfirm") }
    static var designRestoreSuccess: String { manager.localized("design.restoreSuccess") }
    static var designRestoreRecovery: String { manager.localized("design.restoreRecovery") }
    static var designInvalidBackup: String { manager.localized("design.invalidBackup") }
    static var designBackupHint: String { manager.localized("design.backupHint") }
    static var designDemoBanner: String { manager.localized("design.demoBanner") }
    static var designDemoEditHint: String { manager.localized("design.demoEditHint") }
    static var designCurrentValue: String { manager.localized("design.currentValue") }
    static var designPositionDetails: String { manager.localized("design.positionDetails") }
    static var designManagePrices: String { manager.localized("design.managePrices") }
    static var designNoMatches: String { manager.localized("design.noMatches") }
    static var designConfirm: String { manager.localized("design.confirm") }
    static var designRefreshDetails: String { manager.localized("design.refreshDetails") }
    static var designRetryRefresh: String { manager.localized("design.retryRefresh") }
    static var designClose: String { manager.localized("design.close") }
    static var designGoldUnits: String { manager.localized("design.goldUnits") }
    static var designCurrencyEUR: String { manager.localized("design.currencyEUR") }
    static var designUnassignedCategory: String { manager.localized("design.unassignedCategory") }
    static var designHistoryRange: String { manager.localized("design.historyRange") }
}

extension L10n {
    static var designReturnUnavailable: String { manager.localized("design.returnUnavailable") }
}

extension L10n {
    static var designExportRecovery: String { manager.localized("design.exportRecovery") }
    static var designRestoreFailed: String { manager.localized("design.restoreFailed") }
    static var designRecoveryRequired: String { manager.localized("design.recoveryRequired") }
    static var designCorrectionDeltaHint: String { manager.localized("design.correctionDeltaHint") }
    static var designUnitPrice: String { manager.localized("design.unitPrice") }
    static var designOptional: String { manager.localized("design.optional") }
    static var chartMAHelpButton: String { manager.localized("chart.maHelp.button") }
    static var chartMAHelpIntro: String { manager.localized("chart.maHelp.intro") }
    static var chartMAHelp30d: String { manager.localized("chart.maHelp.30d") }
    static var chartMAHelp200d: String { manager.localized("chart.maHelp.200d") }
    static var chartMAHelp7y: String { manager.localized("chart.maHelp.7y") }
    static var chartMAHelpGapTitle: String { manager.localized("chart.maHelp.gapTitle") }
    static var chartMAHelpGap: String { manager.localized("chart.maHelp.gap") }
    static var chartMAHelpLimitsTitle: String { manager.localized("chart.maHelp.limitsTitle") }
    static var chartMAHelpLimits: String { manager.localized("chart.maHelp.limits") }
}

extension L10n {
    static var designClosedPositions: String { manager.localized("design.closedPositions") }
    static var designNoClosedPositions: String { manager.localized("design.noClosedPositions") }
}

extension L10n {
    static var designChoose: String { manager.localized("design.choose") }
    static var designInvestmentReturnShort: String { manager.localized("design.investmentReturnShort") }
    static var designAddCategory: String { manager.localized("design.addCategory") }
    static var designValuesVisible: String { manager.localized("design.valuesVisible") }
    /// "Label: value", with the space French puts before a colon.
    static func designLabelValue(_ label: String, _ value: String) -> String { String(format: manager.localized("design.labelValue"), label, value) }
    static var designDeleteCategoryWarning: String { manager.localized("design.deleteCategoryWarning") }
    static var designCostUnknown: String { manager.localized("design.costUnknown") }
    static var designPositionActionsFooter: String { manager.localized("design.positionActionsFooter") }
}

extension L10n {
    static var designKnownValue: String { manager.localized("design.knownValue") }
    static var designOldestQuote: String { manager.localized("design.oldestQuote") }
}

// MARK: - Branded unlock screen
extension L10n {
    static var lockActionUnlock: String { manager.localized("lock.actionUnlock") }
    static var lockFaceID: String { manager.localized("lock.faceID") }
    static var lockPortfolioLocked: String { manager.localized("lock.portfolioLocked") }
    static var lockAuthenticating: String { manager.localized("lock.authenticating") }
    static var lockPrivacyReassurance: String { manager.localized("lock.privacyReassurance") }
}
