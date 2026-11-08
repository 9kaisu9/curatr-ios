import SwiftUI

/// The one place a theme is chosen, opened from the Account's own Profile (#251): every theme in the
/// registry (`ThemeChoice.all`), in its order, over a sample List card so there's something real to
/// judge. A tap redraws the whole app at once. A free choice, or a paid theme with Curatr Pro, is
/// kept as it's tapped. Without Curatr Pro a paid theme is a preview: Keep opens the paywall, and
/// leaving this screen, or quitting, goes back to what was there.
struct ThemePickerView: View {
    @Environment(ThemeStore.self) private var themes
    @Environment(\.curatrPro) private var curatrPro
    @State private var isPresentingPaywall = false

    private var account: AccountID { curatrPro.accountID }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CuratrSpacing.section) {
                ListCardFace(details: Self.sample)
                    .frame(maxWidth: 200)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                choices
                if let previewing = themes.previewing {
                    keep(previewing)
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.large)
        }
        .curatrScrollEdgeLine()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .curatrNavBar("Theme")
        .onDisappear { themes.endPreview() }
        .curatrSheet(isPresented: $isPresentingPaywall) {
            PaywallView(reason: .theme(themes.previewing?.name ?? "This theme")) {
                themes.record(hasCuratrPro: true, for: account)
                themes.keepPreview(for: account)
                isPresentingPaywall = false
            }
        }
        // The answer may have changed since launch, and decides whether a tap keeps or previews.
        .task {
            if let allowance = try? await curatrPro.voiceEntryAllowance() {
                themes.record(hasCuratrPro: allowance.hasCuratrPro, for: account)
            }
        }
    }

    private var choices: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                ForEach(Array(ThemeChoice.all.enumerated()), id: \.element.id) { index, choice in
                    if index > 0 { Divider() }
                    row(for: choice)
                }
            }
        }
    }

    private func row(for choice: ThemeChoice) -> some View {
        let isChosen = themes.isChosen(choice, for: account)
        return Button {
            themes.choose(choice, for: account)
        } label: {
            HStack(spacing: CuratrSpacing.small) {
                VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                    Text(choice.name)
                        .curatrText(.control)
                    if choice.isPaid {
                        Text(CuratrPro.name)
                            .curatrText(.caption)
                    }
                }
                Spacer(minLength: 0)
                if isChosen {
                    Image(systemName: "checkmark")
                        .foregroundStyle(CuratrColor.text)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.curatr)
        .accessibilityIdentifier("theme-\(choice.id)")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func keep(_ previewing: ThemeChoice) -> some View {
        VStack(spacing: CuratrSpacing.small) {
            Text("You're trying \(previewing.name). Leave this screen to go back.")
                .curatrText(.secondary)
                .multilineTextAlignment(.center)
            CuratrPillButton(title: "Keep \(previewing.name)", fillWidth: true) {
                isPresentingPaywall = true
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// What the sample card shows: a List on its default colours, which follow the theme.
    private static let sample = ListDetails(
        name: "Coffee Spots",
        description: "Flat whites worth the detour.",
        icon: .symbol(name: "cup.and.saucer")
    )
}
