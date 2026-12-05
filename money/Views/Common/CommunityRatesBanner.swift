import SwiftUI
import MoneyKit

/// Offers the manual, once-a-day community load for watchlist currencies the main
/// sources do not publish. Shown only when community rates are on in Settings ▸ Data.
struct CommunityRatesBanner: View {
    var viewModel: DashboardViewModel
    var compact = false

    var body: some View {
        let codes = viewModel.communityCandidates
        if !codes.isEmpty || viewModel.communityMessage != nil {
            VStack(alignment: .leading, spacing: 6) {
                if !codes.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "person.3").foregroundStyle(.secondary).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(headline(codes)).foregroundStyle(.primary)
                            Text(detail).foregroundStyle(.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if viewModel.canLoadCommunityToday {
                            Button {
                                Task { await viewModel.loadCommunityRates() }
                            } label: {
                                if viewModel.isLoadingCommunity {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Text(compact ? "Load" : "Load Community Rates")
                                }
                            }
                            .disabled(viewModel.isLoadingCommunity)
                            .help("Loads today's community rates and a few sampled days of history. Allowed once a day.")
                            .accessibilityLabel("Load community rates")
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                if let message = viewModel.communityMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(MoneyColors.warningText)
                }
            }
            .appFont(.caption)
            .padding(.horizontal, compact ? 12 : 20).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.06))
        }
    }

    private func headline(_ codes: [String]) -> String {
        let list = ListFormatter.localizedString(byJoining: codes)
        return codes.count == 1 ? "\(list) is not in the main sources." : "\(list) are not in the main sources."
    }

    private var detail: String {
        if let next = viewModel.communityNextLoadText { return "Community rates \(next)" }
        return "Community rates can fill the gap. You load them by hand, once a day."
    }
}
