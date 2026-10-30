import SwiftUI

// PROTOTYPE — throwaway, never merge (branch kaisu/prototype-entry-hero).
//
// Question: how should an Entry's photo look, so an Entry's screen reads apart from a List's?
// A switcher at the foot of an Entry's screen flips `EntryHeader` between:
//   0 List   — as PR #230: full-bleed 340pt, the same as a List's screen.
//   1 Framed — the photo as an object: inset in the margins, rounded and bordered like a card,
//              the Rating pill stuck over its foot. Nothing under the status bar.
//   2 Tall   — full-bleed, but portrait 4:5: a close-up subject fills it.
//   3 Poster — full-bleed and taller, the Name on the photo over a dark fade.
// "img" stands in a sample photo for an Entry with no Main Photo of its own, or shows none.

enum EntryHeroVariant: String, CaseIterable {
    case list, framed, tall, poster

    var label: String {
        switch self {
        case .list: "0 List"
        case .framed: "1 Framed"
        case .tall: "2 Tall"
        case .poster: "3 Poster"
        }
    }

    static let storageKey = "prototype.entryHeroVariant"
    static let imageKey = "prototype.entryHeroImage"
}

enum EntryHeroImage: String, CaseIterable {
    case own, sample, none
}

/// The photo, filling its frame: the Entry's own, or the sample when `photoID` is nil.
struct PrototypeEntryPhotoFill: View {
    let photoID: PhotoID?
    var onShow: (UIImage) -> Void = { _ in }

    var body: some View {
        Color.clear
            .overlay {
                if let photoID {
                    PhotoImage(photoID: photoID, onShow: onShow) {
                        Rectangle().fill(CuratrColor.lightGray)
                    }
                } else if let sample = UIImage(named: "PrototypeEntryHeroSample") {
                    Image(uiImage: sample)
                        .resizable()
                        .scaledToFill()
                        .onAppear { onShow(sample) }
                }
            }
            .clipped()
    }
}

#if DEBUG
/// The floating switcher: ‹ variant › img — high-contrast and plainly not part of the design.
struct EntryHeroPrototypeSwitcher: View {
    @AppStorage(EntryHeroVariant.storageKey) private var variant: EntryHeroVariant = .framed
    @AppStorage(EntryHeroVariant.imageKey) private var image: EntryHeroImage = .sample

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Button { variant = step(variant, by: -1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
            Text(variant.label)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(minWidth: 84)
            Button { variant = step(variant, by: 1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
            Divider().frame(height: 20).overlay(.yellow.opacity(0.4))
            Button { image = step(image, by: 1) } label: {
                Text("img:\(image.rawValue)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .foregroundStyle(.black)
                    .background(Capsule().fill(.yellow))
            }
        }
        .foregroundStyle(.yellow)
        .padding(.horizontal, CuratrSpacing.small)
        .padding(.vertical, CuratrSpacing.xs)
        .background(Capsule().fill(.black))
        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
        .accessibilityIdentifier("entryHeroPrototypeSwitcher")
    }

    private func step<T: CaseIterable & Equatable>(_ value: T, by: Int) -> T where T.AllCases == [T] {
        let all = T.allCases
        let index = all.firstIndex(of: value)!
        return all[(index + by + all.count) % all.count]
    }
}
#endif
