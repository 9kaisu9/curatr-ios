import SwiftUI

/// An Account's profile picture in a circle of `size` — fetched as any Photo is, through
/// `PhotoImage` — or, with none set or none to show yet, the default profile icon. Where
/// `opensFullScreen`, a tap on a set picture opens it whole (`photoViewer`).
struct ProfilePictureView: View {
    let picture: PhotoID?
    let size: CGFloat
    var opensFullScreen = false

    @State private var viewedPicture: PhotoID?

    var body: some View {
        if opensFullScreen, let picture {
            Button { viewedPicture = picture } label: { circle }
                .buttonStyle(.curatr)
                .accessibilityLabel("Open profile picture")
                .photoViewer([picture], shown: $viewedPicture)
        } else {
            circle
        }
    }

    private var circle: some View {
        Group {
            if let picture {
                PhotoImage(photoID: picture) { defaultIcon }
            } else {
                defaultIcon
            }
        }
        .frame(width: size, height: size)
        // A circle whatever the look: a profile picture is a person, not a control. Its border is
        // black in both appearances, as a white button's is: grey only helps a dark fill.
        .clipShape(Circle())
        .curatrBorder(literal: Circle(), color: CuratrColor.buttonBorder)
    }

    /// Light mode's white circle and grey figure in both appearances, so in dark it reads with the
    /// white buttons beside it.
    private var defaultIcon: some View {
        Image(systemName: "person.fill")
            .font(.system(size: size * 0.5))
            .foregroundStyle(Self.light.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Self.light.surface)
    }

    private static let light = CuratrTheme.neobrutalism(for: .light)
}
