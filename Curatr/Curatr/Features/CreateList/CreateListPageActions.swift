import SwiftUI

/// The Back/Next/Create List row a create-List page floats over its own bottom edge. Per the RN
/// reference, this lives inside each page (its `bottomActions` is defined once per step, nested
/// in that step's own container) rather than as a screen-level overlay — so it swipes with that
/// page during paging. Only the page-dot indicator is shared and stays fixed across pages.
struct CreateListPageActions: View {
    var onBack: (() -> Void)?
    let primaryTitle: String
    let primaryAction: () -> Void
    var primaryDisabled: Bool = false

    /// This row's total height (button + paddings) — `CreateListFlowView` pads its shared page
    /// dots by this much so they sit above every page's identically-sized row rather than
    /// overlapping it.
    static let height: CGFloat = 44 + CuratrSpacing.medium + CuratrSpacing.large

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            if let onBack {
                CuratrPillButton(title: "Back", filled: false, fillWidth: true, action: onBack)
            }
            CuratrPillButton(title: primaryTitle, fillWidth: true, action: primaryAction)
                .disabled(primaryDisabled)
                .opacity(primaryDisabled ? 0.5 : 1)
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, CuratrSpacing.medium)
        .padding(.bottom, CuratrSpacing.large)
    }
}
