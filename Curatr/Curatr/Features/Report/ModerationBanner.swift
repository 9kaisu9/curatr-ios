import SwiftUI

/// What an operator did, as its owner sees it: on home for a Quarantine, and on each List it
/// reaches. The Report's category and where to ask — never the Report's text, which could
/// identify who sent it (CONTEXT.md, Quarantine). The contact address is also where an appeal goes
/// (OSA s.21; the Terms' complaints and appeals section).
struct ModerationBanner: View {
    let notice: ModerationNotice

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Label(notice.title, systemImage: "exclamationmark.shield")
                .curatrText(.rowTitle)
            Text(notice.message)
                .curatrText(.body)
                .fixedSize(horizontal: false, vertical: true)
            if let mail = URL(string: "mailto:\(ModerationNotice.contactEmail)") {
                Link("Questions or an appeal? \(ModerationNotice.contactEmail)", destination: mail)
                    .curatrText(.control)
                    .underline()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(CuratrSpacing.cardPadding)
        .background(CuratrColor.tintedSurface)
        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.medium).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.medium))
    }
}
