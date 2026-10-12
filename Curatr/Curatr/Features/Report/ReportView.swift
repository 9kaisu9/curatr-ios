import SwiftUI

/// Reporting a List or one of its Entries (CONTEXT.md, Report): a category and the reporter's
/// account of the problem, then a confirmation that it arrived, asking for an email address to tell
/// them what was decided — and saying that's what it's for (DSA Article 16).
///
/// Copyright isn't a category. It leads to the designated agent instead, since a valid claim carries
/// things this form doesn't collect.
struct ReportView: View {
    let subject: ReportSubject
    /// The List's or Entry's name, as the sheet's title shows it.
    let subjectName: String

    @Environment(\.moderationRepository) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ReportDraft()
    @State private var sentReportID: ReportID?
    @State private var email = ""
    @State private var savedEmail: String?
    @State private var isSending = false
    @State private var isShowingCopyright = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: sentReportID == nil ? "Report" : "Report Received") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.section) {
                    if let sentReportID {
                        received(sentReportID)
                    } else {
                        form
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
        }
        .background(CuratrColor.background)
        .alert(
            "Couldn't send that",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Writing the Report

    @ViewBuilder
    private var form: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Report \(subjectName)")
                .font(.muli(22, bold: true))
                .foregroundStyle(CuratrColor.black)
            Text("Tell us what's wrong with this \(subject.entryID == nil ? "List" : "Entry"). Whoever made it is never told who reported it, or what was said.")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
        }
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("What's the problem?")
            ForEach(ReportCategory.allCases, id: \.self) { category in
                choiceRow(category.label, isSelected: draft.category == category) {
                    draft.category = category
                    isShowingCopyright = false
                }
            }
            choiceRow("It's my work, used without permission", isSelected: isShowingCopyright) {
                isShowingCopyright.toggle()
            }
            if isShowingCopyright {
                copyright
            }
        }
        if !isShowingCopyright {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                fieldLabel("What happened?")
                CuratrCard {
                    TextField("Tell us what the problem is", text: $draft.details, axis: .vertical)
                        .font(.muli(14))
                        .foregroundStyle(CuratrColor.black)
                        .tint(CuratrColor.black)
                        .lineLimit(4...10)
                }
                if draft.issues.contains(.detailsTooLong) {
                    issueText("At most \(ReportDraft.maxDetailsLength) characters.")
                }
            }
            CuratrPillButton(title: isSending ? "Sending…" : "Send Report", fillWidth: true, action: send)
                .disabled(isSending || !draft.issues.isEmpty)
                .opacity(draft.issues.isEmpty ? 1 : 0.4)
        }
    }

    /// The designated agent, as the Terms of Use (§7) and the Share Link page's `/copyright`
    /// publish them.
    private var copyright: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Copyright claims go to our designated agent, not a Report.")
                    .font(.muli(14, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text("Kai Su\nJoß-Fritz-Str. 2, 71034 Böblingen, Germany\n\(ModerationNotice.contactEmail)")
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.black)
                    .textSelection(.enabled)
                Text("A valid notice under 17 U.S.C. § 512(c)(3) identifies the work and where it is on Curatr, and includes your contact details, a good-faith statement and your signature.")
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func choiceRow(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: CuratrSpacing.medium) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(CuratrColor.black)
                Text(title)
                    .font(.muli(16))
                    .foregroundStyle(CuratrColor.black)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(CuratrSpacing.cardPadding)
            .background(CuratrColor.white)
            .overlay(RoundedRectangle(cornerRadius: CuratrRadius.medium).stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.medium))
            .contentShape(Rectangle())
        }
        .buttonStyle(.curatr)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: After sending

    @ViewBuilder
    private func received(_ reportID: ReportID) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("We've received your report")
                .font(.muli(22, bold: true))
                .foregroundStyle(CuratrColor.black)
            Text("Thank you. We review every report promptly, and act on credible ones before we've finished looking into them.")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
        }
        if let savedEmail {
            Text("We'll write to \(savedEmail) once we've decided what to do about your report.")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.black)
        } else {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                fieldLabel("Your email address")
                Text("Optional — so we can tell you what we decided. We use it for nothing else.")
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
                CuratrTextField(placeholder: "you@example.com", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                CuratrPillButton(title: isSending ? "Sending…" : "Send", filled: false) { addEmail(to: reportID) }
                    .disabled(isSending || email.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        CuratrPillButton(title: "Done", fillWidth: true) { dismiss() }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.muli(13, bold: true))
            .foregroundStyle(CuratrColor.gray)
    }

    private func issueText(_ text: String) -> some View {
        Text(text)
            .font(.muli(13))
            .foregroundStyle(CuratrColor.error)
    }

    private func send() {
        isSending = true
        Task {
            defer { isSending = false }
            do {
                sentReportID = try await repository.submitReport(draft, about: subject)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func addEmail(to reportID: ReportID) {
        let trimmed = email.trimmingCharacters(in: .whitespaces)
        isSending = true
        Task {
            defer { isSending = false }
            do {
                try await repository.addEmail(trimmed, to: reportID)
                savedEmail = trimmed
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
