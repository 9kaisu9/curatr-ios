import SwiftUI

/// Reporting a List, one of its Entries, or a Profile itself (CONTEXT.md, Report): a category and
/// the reporter's account of the problem, then a confirmation that it arrived, asking for an email
/// address to tell them what was decided — and saying that's what it's for (DSA Article 16).
///
/// Copyright isn't a category. It leads to the designated agent instead, since a valid claim carries
/// things this form doesn't collect.
///
/// An Entry can also be reported as an intimate image of the reporter, or of someone they act for
/// (UK Online Safety Act s.20A). That path asks for the declarations and a contact address up front,
/// and normally hides the Entry at once; its confirmation asks for nothing more.
struct ReportView: View {
    let subject: ReportSubject
    /// The List's or Entry's name, or the Profile's, as the sheet's title shows it.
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
    @State private var isIntimateImage = false
    @State private var intimateDraft = IntimateImageReportDraft()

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
            .curatrScrollEdgeLine()
        }
        .background(CuratrColor.background)
        .curatrErrorDialog("Couldn't send that", message: $errorMessage)
    }

    // MARK: Writing the Report

    @ViewBuilder
    private var form: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Report \(subjectName)")
                .curatrText(.screenTitle)
            Text(subject.prompt)
                .curatrText(.secondary)
        }
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("What's the problem?")
            ForEach(ReportCategory.pickable, id: \.self) { category in
                choiceRow(category.label, isSelected: draft.category == category) {
                    draft.category = category
                    isShowingCopyright = false
                    isIntimateImage = false
                }
            }
            if case .entry = subject {
                choiceRow("An intimate image of me, or of someone I act for", isSelected: isIntimateImage) {
                    isIntimateImage.toggle()
                    isShowingCopyright = false
                    draft.category = nil
                }
            }
            choiceRow("It's my work, used without permission", isSelected: isShowingCopyright) {
                isShowingCopyright.toggle()
                isIntimateImage = false
            }
            if isShowingCopyright {
                copyright
            }
        }
        if isIntimateImage {
            intimateImageForm
        } else if !isShowingCopyright {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                fieldLabel("What happened?")
                CuratrCard {
                    TextField("Tell us what the problem is", text: $draft.details, axis: .vertical)
                        .curatrText(.body)
                        .tint(CuratrColor.text)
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

    /// What an intimate image Report needs, and nothing more (OSA s.20A).
    @ViewBuilder
    private var intimateImageForm: some View {
        Text("We normally hide it straight away, and always act within 48 hours. Whoever posted it is never told who reported it.")
            .curatrText(.secondary)
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("Who is in the image?")
            ForEach(IntimateImageReportDraft.SubjectRole.allCases, id: \.self) { role in
                choiceRow(role.label, isSelected: intimateDraft.subjectRole == role) {
                    intimateDraft.subjectRole = role
                }
            }
        }
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("Your email address")
            Text("So we can tell you what we did. We use it for nothing else.")
                .curatrText(.caption)
            CuratrTextField(placeholder: "you@example.com", text: $intimateDraft.email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("Anything else we should know? (Optional)")
            CuratrCard {
                TextField("Optional", text: $intimateDraft.details, axis: .vertical)
                    .curatrText(.body)
                    .tint(CuratrColor.text)
                    .lineLimit(3...8)
            }
            if intimateDraft.issues.contains(.detailsTooLong) {
                issueText("At most \(ReportDraft.maxDetailsLength) characters.")
            }
        }
        Button {
            intimateDraft.declared.toggle()
        } label: {
            HStack(alignment: .top, spacing: CuratrSpacing.medium) {
                Image(systemName: intimateDraft.declared ? "checkmark.square.fill" : "square")
                    .foregroundStyle(CuratrColor.text)
                Text(IntimateImageReportDraft.declaration)
                    .curatrText(.body)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.curatr)
        .accessibilityAddTraits(intimateDraft.declared ? .isSelected : [])
        CuratrPillButton(title: isSending ? "Sending…" : "Send Report", fillWidth: true, action: sendIntimateImage)
            .disabled(isSending || !intimateDraft.issues.isEmpty)
            .opacity(intimateDraft.issues.isEmpty ? 1 : 0.4)
    }

    /// The designated agent, as the Terms of Use (§7) and the Share Link page's `/copyright`
    /// publish them.
    private var copyright: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Copyright claims go to our designated agent, not a Report.")
                    .curatrText(.control)
                Text("Kai Su\nJoß-Fritz-Str. 2, 71034 Böblingen, Germany\n\(ModerationNotice.contactEmail)")
                    .curatrText(.body)
                    .textSelection(.enabled)
                Text("A valid notice under 17 U.S.C. § 512(c)(3) identifies the work and where it is on Curatr, and includes your contact details, a good-faith statement and your signature.")
                    .curatrText(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func choiceRow(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: CuratrSpacing.medium) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(CuratrColor.text)
                Text(title)
                    .curatrText(.body)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(CuratrSpacing.cardPadding)
            .background(CuratrColor.surface)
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
                .curatrText(.screenTitle)
            Text(
                isIntimateImage
                    ? "Thank you. We look at intimate image reports first, and act on them within 48 hours."
                    : "Thank you. We review every report promptly, and act on credible ones before we've finished looking into them."
            )
            .curatrText(.secondary)
        }
        if let savedEmail {
            Text("We'll write to \(savedEmail) once we've decided what to do about your report. If you disagree with what we decide, reply to that email to appeal.")
                .curatrText(.body)
        } else {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                fieldLabel("Your email address")
                Text("Optional — so we can tell you what we decided. We use it for nothing else.")
                    .curatrText(.caption)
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
            .curatrText(.rowTitle)
    }

    private func issueText(_ text: String) -> some View {
        Text(text)
            .curatrText(.caption, color: CuratrColor.error)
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

    private func sendIntimateImage() {
        guard case let .entry(entryID, listID) = subject else { return }
        isSending = true
        Task {
            defer { isSending = false }
            do {
                sentReportID = try await repository.submitIntimateImageReport(intimateDraft, about: entryID, in: listID)
                // Its address came with it: the confirmation asks for nothing more.
                savedEmail = intimateDraft.trimmedEmail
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
