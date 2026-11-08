import Foundation
import Observation

/// The device's choice of theme (CONTEXT.md, Theme): kept on the device, never synced, and never on
/// the server. A paid theme draws only while the signed-in Account has Curatr Pro, so this also keeps
/// the last known answer for each Account that has signed in here, so a subscriber's theme shows
/// from launch and offline, before the server is asked again. The app checks this on its own: a
/// theme is only how one device draws, so the server enforces nothing.
///
/// Without Curatr Pro, choosing a paid theme previews it: drawn everywhere at once, never stored,
/// and gone when the picker closes or the app quits.
@Observable
@MainActor
final class ThemeStore {
    /// One for the app, made where it starts.
    static let shared = ThemeStore()

    private let defaults: UserDefaults
    private var stored: String?
    private var lastFree: String?
    private var curatrProByAccount: [String: Bool]

    /// A paid theme being tried without Curatr Pro, if any.
    private(set) var previewing: ThemeChoice?

    /// DEBUG only: the theme a UI tour run is held to (`-curatrTourTheme <id>`), whatever's stored
    /// and whoever is signed in, so the tour takes a theme as input without touching Curatr Pro.
    private let tourTheme: ThemeChoice?

    /// The Account signed in when the app last knew, which it draws for at launch until auth says.
    private var lastSignedIn: AccountID?

    private static let curatrProKey = "curatrProByAccount"
    private static let lastSignedInKey = "themeLastSignedInAccount"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        stored = defaults.string(forKey: ThemeChoice.storageKey)
        lastFree = defaults.string(forKey: ThemeChoice.lastFreeStorageKey)
        curatrProByAccount = defaults.dictionary(forKey: Self.curatrProKey) as? [String: Bool] ?? [:]
        lastSignedIn = defaults.string(forKey: Self.lastSignedInKey).flatMap(UUID.init).map(AccountID.init)
        #if DEBUG
        tourTheme = defaults.string(forKey: "curatrTourTheme").flatMap(ThemeChoice.withID)
        #else
        tourTheme = nil
        #endif
    }

    /// The theme the app draws in for `account`, the signed-in Account or `nil` when signed out.
    func drawn(for account: AccountID?) -> ThemeChoice {
        tourTheme ?? previewing ?? ThemeChoice.drawn(stored: stored, lastFree: lastFree, hasCuratrPro: hasCuratrPro(account))
    }

    /// The theme to draw at launch, before auth has said who's signed in: the last signed-in
    /// Account's, so a subscriber's theme shows from the first frame.
    func drawnAtLaunch() -> ThemeChoice {
        drawn(for: lastSignedIn)
    }

    /// Who's signed in, once auth has said; `nil` once signed out.
    func noteSignedIn(_ account: AccountID?) {
        guard lastSignedIn != account else { return }
        lastSignedIn = account
        defaults.set(account?.rawValue.uuidString, forKey: Self.lastSignedInKey)
    }

    /// The server's answer for `account`, from its Voice Entry allowance, which only a subscription
    /// holds monthly. Offline or failed, the last answer stands.
    func refreshCuratrPro(for account: AccountID, from allowance: () async throws -> VoiceEntryAllowance) async {
        guard let answer = try? await allowance() else { return }
        record(hasCuratrPro: answer.hasCuratrPro, for: account)
    }

    /// What the picker marks as chosen: what's drawn, preview included.
    func isChosen(_ choice: ThemeChoice, for account: AccountID?) -> Bool {
        drawn(for: account).id == choice.id
    }

    /// The last answer the server gave for `account`. `false` for one it hasn't answered for yet,
    /// and signed out.
    func hasCuratrPro(_ account: AccountID?) -> Bool {
        account.flatMap { curatrProByAccount[$0.rawValue.uuidString] } ?? false
    }

    /// A tap in the picker: a free choice, or a paid theme with Curatr Pro, applies and is kept; a
    /// paid theme without it is previewed.
    func choose(_ choice: ThemeChoice, for account: AccountID?) {
        if choice.isPaid, !hasCuratrPro(account) {
            previewing = choice
        } else {
            store(choice)
        }
    }

    /// Keeps the theme being previewed, once Curatr Pro has been bought from Keep.
    func keepPreview(for account: AccountID?) {
        guard let previewing, hasCuratrPro(account) else { return }
        store(previewing)
    }

    /// Goes back to what was there before the preview.
    func endPreview() {
        previewing = nil
    }

    /// The server's answer for `account`, at launch, on coming back to the foreground, and after a
    /// purchase.
    func record(hasCuratrPro: Bool, for account: AccountID) {
        guard curatrProByAccount[account.rawValue.uuidString] != hasCuratrPro else { return }
        curatrProByAccount[account.rawValue.uuidString] = hasCuratrPro
        defaults.set(curatrProByAccount, forKey: Self.curatrProKey)
    }

    private func store(_ choice: ThemeChoice) {
        previewing = nil
        if choice.isPaid {
            // The free choice this replaces is the one a lapse returns to. A device from before
            // themes has only ever stored it as `stored`.
            if let current = stored.flatMap(ThemeChoice.withID), !current.isPaid {
                set(&lastFree, current.id, forKey: ThemeChoice.lastFreeStorageKey)
            }
        } else {
            set(&lastFree, choice.id, forKey: ThemeChoice.lastFreeStorageKey)
        }
        set(&stored, choice.id, forKey: ThemeChoice.storageKey)
    }

    private func set(_ value: inout String?, _ id: String, forKey key: String) {
        value = id
        defaults.set(id, forKey: key)
    }
}
