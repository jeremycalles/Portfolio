import SwiftUI

// MARK: - Change Label (Shared)
struct ChangeLabel: View {
    let change: Double
    
    var body: some View {
        HStack(spacing: 2) {
            if let symbol = AppTheme.changeSymbol(change) {
                Image(systemName: symbol)
                    .font(.caption2)
            }
            Text(formatPercentChange(change))
                .font(.caption)
        }
        .foregroundColor(AppTheme.changeTextColor(change))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppTheme.changeAccessibilityLabel(change))
        .accessibilityValue(formatPercent(abs(change)))
    }
}

// MARK: - Previews

#Preview("ChangeLabel Positive") {
    ChangeLabel(change: 7.63)
        .padding()
}

#Preview("ChangeLabel Negative") {
    ChangeLabel(change: -3.21)
        .padding()
}
