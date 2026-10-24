import SwiftUI

/// What an Account that owns no Lists sees wherever its Lists would be (#179): the Starters, each a
/// List card that fills in Create List, and Start from Scratch for the blank builder.
struct StartersView: View {
    let onStart: (NewListStart) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                Text("Start your first List")
                    .curatrText(.screenTitle)
                Text("Rate anything. Pick a Starter to change as you like, or build your own.")
                    .curatrText(.secondary)
            }
            // Above the Starters, not after them: with this many, the end of the grid is a long
            // scroll away.
            CuratrPillButton(title: "Start from Scratch", filled: false, fillWidth: true) {
                onStart(.scratch)
            }
            ListGridLayout {
                ForEach(Starter.all) { starter in
                    Button { onStart(NewListStart(starter: starter)) } label: {
                        ListCardFace(details: ListDetails(name: starter.name, icon: starter.icon))
                    }
                    .buttonStyle(.curatr)
                    .accessibilityLabel("\(starter.name), Starter")
                }
            }
        }
    }
}
