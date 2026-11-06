import SwiftUI

/// The one paywall (#249): opens with why it's showing — out of Voice Entries, at the List limit,
/// or asked for from the Profile — then what Curatr Pro includes, then the ways to buy it.
///
/// It lists only paid features that have shipped (`CuratrPro.includes`), and never suggests paying
/// is the only way to keep using what's there: typing an Entry is free, and every List already made
/// stays open. Family Sharing stays off for the subscription (#7's one-way door), so there's
/// nothing here about sharing it.
///
/// Once the server has recorded a purchase or restore it calls `onSubscribed` and leaves closing to
/// the caller, which may close it or carry on in the same sheet — Create List does. Close always
/// dismisses.
struct PaywallView: View {
    let reason: PaywallReason
    var onSubscribed: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.curatrPro) private var curatrPro

    @State private var offers: [SubscriptionOffer]?
    @State private var loadFailed = false
    /// What a subscription buys a month, as the server says. `nil` until it does, when the paywall
    /// says Voice Entries without a number rather than one that may be wrong.
    @State private var monthlyVoiceEntries: Int?
    @State private var isWorking = false
    @State private var notice: String?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: CuratrPro.name, onClose: { dismiss() })
            ScrollView {
                VStack(spacing: CuratrSpacing.section) {
                    VStack(spacing: CuratrSpacing.small) {
                        Text(reason.headline)
                            .curatrText(.modalTitle)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("paywall-reason")
                        if let message = reason.message {
                            Text(message)
                                .curatrText(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    includes
                    offerButtons
                    if let notice {
                        Text(notice)
                            .curatrText(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    CuratrPillButton(title: "Restore Purchases", filled: false, fillWidth: true, action: restore)
                        .disabled(isWorking)
                    Text(finePrint)
                        .curatrText(.caption)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.section)
            }
            .curatrScrollEdgeLine()
        }
        .background(CuratrColor.background)
        .task { await loadOffers() }
        .task { monthlyVoiceEntries = try? await curatrPro.voiceEntryAllowance().monthlyAllowance }
        .curatrErrorDialog("Couldn't subscribe", message: $errorMessage)
    }

    private var includes: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                Text("\(CuratrPro.name) includes")
                    .curatrText(.rowTitle)
                ForEach(CuratrPro.includes(monthlyVoiceEntries: monthlyVoiceEntries), id: \.self) { line in
                    Label {
                        Text(line).curatrText(.body)
                    } icon: {
                        Image(systemName: "checkmark")
                            .foregroundStyle(CuratrColor.text)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var finePrint: String {
        let renews = "Renews automatically until you cancel it in Settings › Apple Account › Subscriptions."
        guard let monthlyVoiceEntries else { return "\(renews) Voice Entries reset on the 1st of each month (UTC)." }
        return "\(renews) \(monthlyVoiceEntries) Voice Entries a calendar month, resetting on the 1st (UTC)."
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
                    .curatrText(.secondary, color: CuratrColor.error)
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
            let loaded = try await curatrPro.subscriptionStore.offers()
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
            switch try await curatrPro.subscriptionStore.purchase(offer.id, for: curatrPro.accountID) {
            case .subscribed:
                onSubscribed()
            case .pending:
                notice = "Your purchase is waiting for approval. \(CuratrPro.name) unlocks as soon as it's approved."
            case .cancelled:
                break
            }
        }
    }

    private func restore() {
        run {
            switch try await curatrPro.subscriptionStore.restorePurchases(for: curatrPro.accountID) {
            case .restored:
                onSubscribed()
            case .nothingToRestore:
                notice = "There's no \(CuratrPro.name) subscription on this Apple Account to restore."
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
}
