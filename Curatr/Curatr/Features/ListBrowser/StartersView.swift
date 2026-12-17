import SwiftUI

/// What an Account that owns no Lists sees wherever its Lists would be (#179): the Starters, each a
/// List card that fills in Create List, Start from Scratch for the blank builder, and Describe a List
/// (#245) for one AI proposes from the idea.
struct StartersView: View {
    let onStart: (NewListStart) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                Text("Start your first List")
                    .curatrText(.screenTitle)
                Text("Rate anything. Pick a Starter to change as you like, describe your idea, or build your own.")
                    .curatrText(.secondary)
            }
            // Above the Starters, not after them: with this many, the end of the grid is a long
            // scroll away.
            // Side by side, or one above the other when the text is too big for that.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: CuratrSpacing.small) { startButtons }
                VStack(spacing: CuratrSpacing.small) { startButtons }
            }
            StarterGrid { onStart(NewListStart(starter: $0)) }
        }
    }
}

extension StartersView {
    @ViewBuilder
    private var startButtons: some View {
        CuratrPillButton(title: "Start from Scratch", filled: false, fillWidth: true) {
            onStart(.scratch)
        }
        CuratrPillButton(title: "Describe a List", filled: false, fillWidth: true) {
            onStart(.describe)
        }
    }
}

/// Every Starter as a List card, in the two-column grid every set of List cards sits in.
struct StarterGrid: View {
    let onPick: (Starter) -> Void

    var body: some View {
        ListGridLayout {
            ForEach(Starter.all) { starter in
                Button { onPick(starter) } label: {
                    ListCardFace(details: ListDetails(
                        name: starter.name,
                        icon: starter.icon,
                        cardColor: starter.cardColor
                    ))
                }
                .buttonStyle(.curatr)
                .accessibilityLabel("\(starter.name), Starter")
            }
        }
    }
}

extension View {
    /// The Starters as a sheet, for an Account that already has Lists and asks for them (#179):
    /// Create List's "Use a Starter", or a long-press on "+". `onPick` runs once the sheet has gone,
    /// so whatever it presents next — Create List, a confirmation — isn't dropped for arriving while
    /// this is still dismissing.
    func starterGallerySheet(isPresented: Binding<Bool>, onPick: @escaping (Starter) -> Void) -> some View {
        modifier(StarterGallerySheet(isPresented: isPresented, onPick: onPick))
    }
}

private struct StarterGallerySheet: ViewModifier {
    @Binding var isPresented: Bool
    let onPick: (Starter) -> Void

    @State private var picked: Starter?

    func body(content: Content) -> some View {
        content.curatrSheet(isPresented: $isPresented, onDismiss: {
            if let picked {
                self.picked = nil
                onPick(picked)
            }
        }) {
            VStack(spacing: 0) {
                CuratrModalHeader(title: "Starters", onClose: { isPresented = false })
                ScrollView {
                    VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                        Text("Pick one to fill in your List. You can change all of it before saving.")
                            .curatrText(.secondary)
                        StarterGrid { starter in
                            picked = starter
                            isPresented = false
                        }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.vertical, CuratrSpacing.large)
                }
                .curatrScrollEdgeLine()
            }
            .background(CuratrColor.background)
        }
    }
}
