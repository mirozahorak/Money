import SwiftUI

/// The base currency control in the dashboard header and the menu bar panel: a bordered
/// button with the flag, code and a chevron, so it is clear that it can be changed.
/// It opens a searchable list rather than a 200-item menu.
struct BaseCurrencyButton: View {
    @Bindable var viewModel: DashboardViewModel
    var size: AppTextStyle = .title3
    @State private var isChoosing = false

    private var current: CurrencyChoice? { Currency.choice(for: viewModel.baseCurrency) }

    var body: some View {
        Button { isChoosing.toggle() } label: {
            HStack(spacing: 5) {
                if let flag = current?.flag { Text(flag) }
                Text(viewModel.baseCurrency).appFont(size, weight: .semibold)
                Image(systemName: "chevron.up.chevron.down")
                    .appFont(.caption, weight: .semibold)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .buttonStyle(.bordered)
        .fixedSize()
        .help("Change the base currency. Other currencies are shown per 1 \(viewModel.baseCurrency).")
        .accessibilityLabel("Base currency")
        .accessibilityValue(current.map { "\($0.name), \($0.code)" } ?? viewModel.baseCurrency)
        .accessibilityHint("Opens a list of currencies")
        .popover(isPresented: $isChoosing, arrowEdge: .bottom) {
            CurrencyChoiceList(selected: viewModel.baseCurrency) { code in
                viewModel.updateBaseCurrency(code)
                isChoosing = false
            }
            .appTextScale()
        }
    }
}

/// A searchable list of every currency Money supports. Return picks the first match.
struct CurrencyChoiceList: View {
    let selected: String
    let onChoose: (String) -> Void
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var matches: [CurrencyChoice] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let all = Currency.choices.sorted { $0.code < $1.code }
        guard !text.isEmpty else { return all }
        return all.filter {
            $0.code.localizedCaseInsensitiveContains(text) || $0.name.localizedCaseInsensitiveContains(text)
                || $0.country.localizedCaseInsensitiveContains(text)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search by code, name or country", text: $query)
                .textFieldStyle(.roundedBorder)
                .appFont(.body)
                .focused($searchFocused)
                .onSubmit { if let first = matches.first { onChoose(first.code) } }
                .padding(10)
                .accessibilityLabel("Search currencies")
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(matches) { choice in
                            Button { onChoose(choice.code) } label: {
                                HStack(spacing: 8) {
                                    Text(choice.flag)
                                    Text(choice.code).appFont(.body, weight: .semibold).monospaced()
                                    Text(choice.name).appFont(.body).foregroundStyle(.secondary).lineLimit(1)
                                    Spacer(minLength: 4)
                                    if choice.code == selected {
                                        Image(systemName: "checkmark").foregroundStyle(MoneyColors.tint)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(choice.code)
                            .accessibilityLabel("\(choice.name), \(choice.code)")
                            .accessibilityAddTraits(choice.code == selected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                .overlay {
                    if matches.isEmpty { Text("No matching currencies").appFont(.body).foregroundStyle(.secondary) }
                }
                .onAppear { proxy.scrollTo(selected, anchor: .center) }
            }
        }
        .frame(width: 320, height: 380)
        .onAppear { searchFocused = true }
    }
}
