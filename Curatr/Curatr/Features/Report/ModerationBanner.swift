import SwiftUI

/// What an operator did, as its owner sees it: on home for a Quarantine, and on each List it
/// reaches. The Report's category and where to ask — never the Report's text, which could
/// identify who sent it (CONTEXT.md, Quarantine).
struct ModerationBanner: View {
    let notice: ModerationNotice

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Label(notice.title, systemImage: "exclamationmark.shield")
                .font(.muli(15, bold: true))
                .foregroundStyle(CuratrColor.black)
            Text(notice.message)
                .font(.muli(14))
                .foregroundStyle(CuratrColor.black)
                .fixedSize(horizontal: false, vertical: true)
            if let mail = URL(string: "mailto:\(ModerationNotice.contactEmail)") {
                Link("Questions? \(ModerationNotice.contactEmail)", destination: mail)
                    .font(.muli(14, bold: true))
                    .foregroundStyle(CuratrColor.black)
                    .underline()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(CuratrSpacing.cardPadding)
        .background(CuratrColor.primary)
        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.medium).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.medium))
    }
}
