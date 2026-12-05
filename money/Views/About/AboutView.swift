import SwiftUI

/// Links to this project.
///
/// Update `repository` if the public repository moves. While it is nil, the About window
/// and the Help menu hide the source, issue and licence links.
enum ProjectLinks {
    static let repository: URL? = URL(string: "https://github.com/mirozahorak/Money")
    static var issues: URL? { repository?.appending(path: "issues") }
    static var license: URL? { repository?.appending(path: "blob/main/LICENSE") }
    /// The developer's page listing their other apps (About and Help ▸ More Apps by This
    /// Developer…). Same page as in FastPlayer and X Bookmark Browser.
    static let moreApps = URL(string: "https://mirozahorak.github.io/misia-apps/")!
}

struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return String(localized: "Version \(short) (\(build))")
    }

    private var copyright: String? {
        Bundle.main.infoDictionary?["NSHumanReadableCopyright"] as? String
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Money")
                    .appFont(size: 25, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text(version)
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Text("Daily reference exchange rates for the currencies you follow, in a window, the menu bar and a desktop widget. No account, no ads, no tracking.")
                    .appFont(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                if let repository = ProjectLinks.repository {
                    HStack(spacing: 16) {
                        Link("Source Code", destination: repository)
                        if let issues = ProjectLinks.issues { Link("Report an Issue", destination: issues) }
                        if let license = ProjectLinks.license { Link("MIT License", destination: license) }
                    }
                    .appFont(.callout)
                    .padding(.top, 6)
                } else {
                    Text("Free and open source under the MIT License.")
                        .appFont(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 28)
            .padding(.bottom, 20)

            Divider()

            Link(destination: ProjectLinks.moreApps) {
                HStack(spacing: 12) {
                    Image(systemName: "square.grid.2x2")
                        .appFont(size: 18)
                        .frame(width: 36, height: 36)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("More Apps by This Developer")
                            .appFont(.body, weight: .semibold)
                            .foregroundStyle(.primary)
                        Text("Small, focused Mac apps")
                            .appFont(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.up.right")
                        .appFont(.callout)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
            .accessibilityHint(Text("Opens the developer’s website"))

            if let copyright {
                Text(copyright)
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 18)
            }
        }
        .frame(width: 440)
        .tint(MoneyColors.tint)
    }
}

#Preview {
    AboutView()
}
