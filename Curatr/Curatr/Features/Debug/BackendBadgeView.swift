import SwiftUI

#if DEBUG
/// Says, on screen, which data layer this build is actually running against.
///
/// The choice is made at compile time by the `REAL_BACKEND` flag (see `project.yml`), so outside
/// Xcode there is nothing to see it in — and the failure it hides is silent and expensive: create a
/// List on the fake, watch it save, close the app, and it was never anywhere. That is easy to
/// mistake for a persistence bug. On a phone, where there's no scheme selector in view at all,
/// there was no way to tell at all.
///
/// Reads the same `REAL_BACKEND` flag and the same `SupabaseConfig.url` the repositories do, rather
/// than anything restating them, so it can't drift out of agreement with what the app is really
/// doing. DEBUG-only in full: the whole file compiles out of Release, so there is nothing to
/// remember to take out before shipping.
struct BackendBadgeView: View {
    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(Color.white)
            .padding(.horizontal, CuratrSpacing.small)
            .padding(.vertical, CuratrSpacing.xs)
            // A capsule whatever the look: it's the build's, not Curatr's.
            .background(Capsule().fill(background))
            .accessibilityLabel(accessibilityLabel)
    }

    private var label: String {
        #if REAL_BACKEND
        // The host, not the whole URL: it's the part that distinguishes the local stack from a
        // deployed project, and it has to fit on one line on a phone.
        "LIVE · \(SupabaseConfig.url.host() ?? "?")"
        #else
        "FAKE · NOTHING IS SAVED"
        #endif
    }

    private var accessibilityLabel: String {
        #if REAL_BACKEND
        "Running against the real backend at \(SupabaseConfig.url.host() ?? "an unknown host")"
        #else
        "Running against fake data. Nothing is saved."
        #endif
    }

    /// Red for the fake, because that is the one that quietly loses work — the colour is the
    /// warning, and the live build is the unremarkable case.
    private var background: Color {
        #if REAL_BACKEND
        Color(hex: 0x666666)
        #else
        Color(hex: 0xDC2626)
        #endif
    }
}

#Preview {
    BackendBadgeView()
}
#endif
