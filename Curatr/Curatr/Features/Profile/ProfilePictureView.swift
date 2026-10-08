import SwiftUI

/// An Account's profile picture in a circle of `size` — fetched as any Photo is, through
/// `PhotoImage` — or, with none set or none to show yet, the default profile icon.
struct ProfilePictureView: View {
    let picture: PhotoID?
    let size: CGFloat

    var body: some View {
        Group {
            if let picture {
                PhotoImage(photoID: picture) { defaultIcon }
            } else {
                defaultIcon
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(Circle())
    }

    private var defaultIcon: some View {
        Image(systemName: "person.fill")
            .font(.system(size: size * 0.5))
            .foregroundStyle(CuratrColor.gray)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.white)
    }
}
