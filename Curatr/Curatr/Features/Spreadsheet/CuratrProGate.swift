import SwiftUI

/// Opens `content` for an Account with Curatr Pro, and the paywall with `reason` for one without —
/// carrying on into `content` once it subscribes, as Create List does. The check is advisory: the
/// server holds what it handles whatever this says. A check that can't be made says so and offers
/// another try, rather than guessing either way.
struct CuratrProGate<Content: View>: View {
    let reason: PaywallReason
    @ViewBuilder let content: () -> Content

    private enum Phase: Equatable {
        case checking
        case failed
        case paywall
        case open
    }

    @Environment(\.curatrPro) private var curatrPro
    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.checking

    var body: some View {
        Group {
            switch phase {
            case .checking:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                VStack(spacing: 0) {
                    CuratrModalHeader(title: CuratrPro.name, onClose: { dismiss() })
                    VStack(spacing: CuratrSpacing.medium) {
                        Text("Couldn't check \(CuratrPro.name)")
                            .curatrText(.sectionTitle)
                        Text("Check your connection and try again.")
                            .curatrText(.secondary)
                        CuratrPillButton(title: "Try Again") { Task { await check() } }
                    }
                    .frame(maxHeight: .infinity)
                    .padding(.horizontal, CuratrSpacing.section)
                }
            case .paywall:
                PaywallView(reason: reason) { phase = .open }
            case .open:
                content()
            }
        }
        .background(CuratrColor.background)
        .task {
            guard phase == .checking else { return }
            await check()
        }
    }

    private func check() async {
        phase = .checking
        do {
            phase = try await curatrPro.voiceEntryAllowance().hasCuratrPro ? .open : .paywall
        } catch {
            phase = .failed
        }
    }
}
