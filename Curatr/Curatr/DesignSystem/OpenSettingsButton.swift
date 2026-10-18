import SwiftUI

/// The way back from a permission the user refused — microphone, location — to the one place iOS
/// lets them change it: Curatr's page in Settings.
struct OpenSettingsButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        CuratrPillButton(title: "Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
            }
        }
    }
}
