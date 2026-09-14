import SwiftUI

/// Answers the ticket's question: "what will adding an Entry to this Schema actually look
/// like?" A read-only sheet — closing it always returns to the builder with the draft
/// unchanged, since nothing here can mutate it. Name, Main Photo and Rating are never part of
/// the Schema (per CONTEXT.md), so they render first in their own card, visually distinct from
/// the owner's own Fields below.
struct EntryPreviewView: View {
    let draft: SchemaDraft

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Add Entry — preview", onClose: { dismiss() })
            ScrollView {
                VStack(spacing: CuratrSpacing.medium) {
                    fixedHeaderCard
                    ForEach(draft.fields) { field in
                        CuratrCard {
                            fieldRow(for: field)
                        }
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.medium)
                .padding(.bottom, CuratrSpacing.section)
            }
        }
        .background(CuratrColor.background)
        .presentationDetents([.large])
    }

    // MARK: Fixed header

    private var fixedHeaderCard: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                fixedRow(label: "Name", caption: "Required")
                fixedRow(label: "Main Photo", caption: "Optional")
                if draft.ratingEnabled {
                    fixedRow(label: "Rating", caption: "0.0–10.0")
                }
            }
        }
    }

    private func fixedRow(label: String, caption: String) -> some View {
        HStack {
            Text(label)
                .font(.muli(14, bold: true))
                .foregroundStyle(CuratrColor.black)
            Spacer()
            Text(caption)
                .font(.muli(13))
                .foregroundStyle(CuratrColor.gray)
        }
    }

    // MARK: Fields

    private func fieldRow(for field: FieldDraft) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                Text(field.displayName)
                    .font(.muli(14, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text(field.previewCaption)
                    .font(.muli(12))
                    .foregroundStyle(CuratrColor.gray)
            }
            Spacer()
            if field.isRequired {
                Text("Required")
                    .font(.muli(11, bold: true))
                    .foregroundStyle(CuratrColor.rating)
            }
        }
    }
}
