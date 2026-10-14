import SwiftUI

/// What a tap on "Record a Voice Entry" opens once the Trial Grant is spent and no subscription
/// buys more (#92) — instead of recording, since Voice Entry checks before it records, never after
/// (#7). Subscribing is the only way on: there is no smaller plan, and typing an Entry is never
/// metered at all.
///
/// Family Sharing stays off for the subscription (#7's one-way door), so there's nothing here about
/// sharing it.
struct PaywallView: View {
    let subscriptionStore: SubscriptionStore
    let accountID: AccountID
    /// What a subscription buys a month, as the server says (`VoiceEntryAllowance.monthlyAllowance`).
    let monthlyAllowance: Int
    /// Called once the server has recorded a purchase or restore, so the caller can re-read the
    /// allowance.
    var onSubscribed: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var offers: [SubscriptionOffer]?
    @State private var loadFailed = false
    @State private var isWorking = false
    @State private var notice: String?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Voice Entry", onClose: { dismiss() }, closeButtonBackground: CuratrColor.primary)
            ScrollView {
                VStack(spacing: CuratrSpacing.section) {
                    VStack(spacing: CuratrSpacing.small) {
                        Text("You've used the Voice Entries you had to try")
                            .font(.muli(20, bold: true))
                            .foregroundStyle(CuratrColor.black)
                            .multilineTextAlignment(.center)
                        Text("Subscribe for \(monthlyAllowance) Voice Entries every month. Typing an Entry is always free.")
                            .font(.muli(14))
                            .foregroundStyle(CuratrColor.gray)
                            .multilineTextAlignment(.center)
                    }
                    offerButtons
                    if let notice {
                        Text(notice)
                            .font(.muli(13))
                            .foregroundStyle(CuratrColor.gray)
                            .multilineTextAlignment(.center)
                    }
                    CuratrPillButton(title: "Restore Purchases", filled: false, fillWidth: true, action: restore)
                        .disabled(isWorking)
                    Text("Renews automatically until you cancel it in Settings › Apple Account › Subscriptions. \(monthlyAllowance) Voice Entries a calendar month, resetting on the 1st (UTC).")
                        .font(.muli(12))
                        .foregroundStyle(CuratrColor.gray)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.section)
            }
        }
        .background(CuratrColor.background)
        .task { await loadOffers() }
        .alert(
            "Couldn't subscribe",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var offerButtons: some View {
        if let offers {
            VStack(spacing: CuratrSpacing.medium) {
                ForEach(offers) { offer in
                    CuratrPillButton(title: Self.title(for: offer), fillWidth: true, action: { purchase(offer) })
                        .disabled(isWorking)
                }
            }
        } else if loadFailed {
            VStack(spacing: CuratrSpacing.medium) {
                Text(SubscriptionStoreError.unavailable.localizedDescription)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.error)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Try again", action: { Task { await loadOffers() } })
            }
        } else {
            ProgressView()
        }
    }

    static func title(for offer: SubscriptionOffer) -> String {
        switch offer.period {
        case .month: return "\(offer.displayPrice) a month"
        case .year: return "\(offer.displayPrice) a year"
        }
    }

    private func loadOffers() async {
        loadFailed = false
        do {
            let loaded = try await subscriptionStore.offers()
            // Nothing to buy is no better than failing to ask: say so, never show an empty space.
            if loaded.isEmpty {
                loadFailed = true
            } else {
                offers = loaded
            }
        } catch {
            loadFailed = true
        }
    }

    private func purchase(_ offer: SubscriptionOffer) {
        run {
            switch try await subscriptionStore.purchase(offer.id, for: accountID) {
            case .subscribed:
                finish()
            case .pending:
                notice = "Your purchase is waiting for approval. Voice Entry unlocks as soon as it's approved."
            case .cancelled:
                break
            }
        }
    }

    private func restore() {
        run {
            switch try await subscriptionStore.restorePurchases(for: accountID) {
            case .restored:
                finish()
            case .nothingToRestore:
                notice = "There's no Curatr subscription on this Apple Account to restore."
            }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        isWorking = true
        notice = nil
        Task {
            defer { isWorking = false }
            do {
                try await work()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func finish() {
        onSubscribed()
        dismiss()
    }
}
