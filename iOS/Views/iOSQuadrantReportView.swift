import SwiftUI
import Charts

struct iOSQuadrantReportView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @Environment(\.dynamicTypeSize) private var typeSize
    let privacyMode: Bool
    @State private var byAccount = false
    @State private var detailQuadrant: Quadrant?

    private var groups: [AllocationGroup] {
        if byAccount {
            return viewModel.bankAccounts.map { account in
                AllocationGroup(id: "account-\(account.id)", name: account.displayName,
                    holdings: viewModel.cachedHoldingDetailsByAccount[account.id] ?? [], colorID: account.id)
            }.filter { !$0.holdings.isEmpty }.sorted { $0.value > $1.value }
        }
        let details = viewModel.cachedHoldingDetailsByAccount.values.flatMap { $0 }
        var groups = viewModel.quadrants.map { quadrant in
            let isins = Set(viewModel.instruments.filter { $0.quadrantId == quadrant.id }.map(\.isin))
            return AllocationGroup(id: "category-\(quadrant.id)", name: quadrant.name,
                holdings: details.filter { isins.contains($0.isin) }, quadrant: quadrant, colorID: quadrant.id)
        }
        let unassigned = Set(viewModel.instruments.filter { $0.quadrantId == nil }.map(\.isin))
        groups.append(AllocationGroup(id: "unassigned", name: L10n.designUnassignedCategory, holdings: details.filter { unassigned.contains($0.isin) }))
        return groups.filter { !$0.holdings.isEmpty }.sorted { $0.value > $1.value }
    }

    var body: some View {
        List {
            Section {
                Picker(L10n.designAllocation, selection: $byAccount) {
                    Text(L10n.designCategories).tag(false)
                    Text(L10n.navAccounts).tag(true)
                }.pickerStyle(.segmented)
            }
            if groups.isEmpty {
                ContentUnavailableView(L10n.designNoAllocation, systemImage: "chart.pie")
            }
            let total = groups.reduce(0) { $0 + $1.value }
            if !groups.isEmpty {
                Section { allocationChart(total: total) }
            }
            Section {
                ForEach(groups) { group in
                    NavigationLink {
                        List {
                            if let quadrant = group.quadrant {
                                Button { detailQuadrant = quadrant } label: {
                                    Label(L10n.chartShowDetailedChart, systemImage: "chart.xyaxis.line")
                                }
                            }
                            ForEach(group.holdings.sorted { ($0.currentValueEUR ?? 0) > ($1.currentValueEUR ?? 0) }) { holding in
                                NavigationLink {
                                    HoldingDetailView(accountId: holding.accountId, isin: holding.isin, privacyMode: privacyMode)
                                } label: { iOSHoldingRow(detail: holding, privacyMode: privacyMode) }
                            }
                        }.navigationTitle(group.name)
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                            layout {
                                Text(group.name).font(.headline)
                                if !typeSize.isAccessibilitySize { Spacer() }
                                Text(privacyMode ? L10n.privacyHiddenLong : total > 0 ? formatPercent(group.value / total * 100, fractionDigits: 1) : L10n.generalNA)
                                    .monospacedDigit()
                            }
                            if !privacyMode {
                                ProgressView(value: total > 0 ? group.value / total : 0)
                                    .tint(AppTheme.allocationColor(id: group.colorID)).accessibilityHidden(true)
                                Text(formatCurrency(group.value, currency: "EUR")).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 8).accessibilityElement(children: .combine)
                    }
                }
            } footer: {
                if groups.contains(where: { $0.holdings.contains(where: { $0.currentValueEUR == nil }) }) {
                    Text(L10n.designUnavailablePrices)
                }
            }
            Section {
                NavigationLink(L10n.designManageAccounts) { iOSAccountsManagementView() }
                NavigationLink(L10n.designManageCategories) { iOSCategoriesManagementView() }
            }
        }
        .listStyle(.insetGrouped)
        .sheet(item: $detailQuadrant) { quadrant in
            QuadrantTrendDetailView(quadrant: quadrant)
                .environmentObject(viewModel)
        }
        .refreshable { await viewModel.startRefreshTask(showCompletionDelay: false).value }
    }

    /// Donut in the same colours as the bars, total in the middle. Proportions are
    /// sensitive too: privacy mode hides the chart along with the amounts.
    @ViewBuilder
    private func allocationChart(total: Double) -> some View {
        if privacyMode {
            PrivateValuesPlaceholder()
        } else {
            Chart(groups) { group in
                SectorMark(angle: .value(L10n.generalTotal, group.value), innerRadius: .ratio(0.62), angularInset: 1.5)
                    .foregroundStyle(AppTheme.allocationColor(id: group.colorID))
                    .cornerRadius(3)
            }
            .chartLegend(.hidden)
            .chartBackground { _ in
                VStack(spacing: 2) {
                    Text(L10n.generalTotal).font(.caption).foregroundStyle(.secondary)
                    Text(formatCurrency(total, currency: "EUR"))
                        .font(AppTheme.Typography.value)
                        .minimumScaleFactor(0.5).lineLimit(1)
                }
                // Stay inside the hole (62 % of the chart height).
                .frame(width: (typeSize.isAccessibilitySize ? 280 : 200) * 0.62 - 16)
            }
            .frame(height: typeSize.isAccessibilitySize ? 280 : 200)
            .padding(.vertical, AppTheme.Spacing.small)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.generalTotal)
            .accessibilityValue(formatCurrency(total, currency: "EUR"))
        }
    }
}

private struct AllocationGroup: Identifiable {
    let id: String
    let name: String
    let holdings: [HoldingDetail]
    var quadrant: Quadrant? = nil
    /// Stable id for `AppTheme.allocationColor`; nil (grey) for uncategorized.
    var colorID: Int? = nil
    var value: Double { holdings.compactMap(\.currentValueEUR).reduce(0, +) }
}

struct iOSAccountsManagementView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @AppStorage("privacyMode") private var privacyMode = false
    @State private var showingAdd = false
    @State private var deletingAccount: BankAccount?
    var body: some View {
        List {
            ForEach(viewModel.bankAccounts) { account in
                NavigationLink {
                    iOSAllHoldingsView(privacyMode: privacyMode, accountId: account.id).navigationTitle(account.displayName)
                } label: { Text(account.displayName) }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) { deletingAccount = account } label: { Label(L10n.generalDelete, systemImage: "trash") }
                        .disabled(viewModel.demoMode.isDemoModeEnabled)
                }
            }
            Button { showingAdd = true } label: { Label(L10n.accountsAddAccount, systemImage: "plus") }
                .disabled(viewModel.demoMode.isDemoModeEnabled)
        }
        .navigationTitle(L10n.designManageAccounts)
        .sheet(isPresented: $showingAdd) { AddBankAccountSheet() }
        .confirmationDialog(L10n.designDeleteAccountWarning, isPresented: Binding(get: { deletingAccount != nil }, set: { if !$0 { deletingAccount = nil } }), titleVisibility: .visible) {
            if let account = deletingAccount {
                Button(L10n.generalDelete, role: .destructive) { Task { await viewModel.deleteBankAccount(id: account.id) } }
            }
        }
    }
}

struct iOSCategoriesManagementView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var showingAdd = false
    @State private var deletingQuadrant: Quadrant?
    var body: some View {
        List {
            // Same pattern as accounts: swipe, then confirm.
            ForEach(viewModel.quadrants) { quadrant in
                Text(quadrant.name)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { deletingQuadrant = quadrant } label: { Label(L10n.generalDelete, systemImage: "trash") }
                            .disabled(viewModel.demoMode.isDemoModeEnabled)
                    }
            }
            Button { showingAdd = true } label: { Label(L10n.quadrantsAddQuadrant, systemImage: "plus") }
                .disabled(viewModel.demoMode.isDemoModeEnabled)
        }.navigationTitle(L10n.designManageCategories)
            .sheet(isPresented: $showingAdd) { AddQuadrantSheet() }
            .confirmationDialog(L10n.designDeleteCategoryWarning, isPresented: Binding(get: { deletingQuadrant != nil }, set: { if !$0 { deletingQuadrant = nil } }), titleVisibility: .visible) {
                if let quadrant = deletingQuadrant {
                    Button(L10n.generalDelete, role: .destructive) {
                        Task { await viewModel.deleteQuadrant(id: quadrant.id); await viewModel.recomputeDashboardCache() }
                    }
                }
            }
    }
}
