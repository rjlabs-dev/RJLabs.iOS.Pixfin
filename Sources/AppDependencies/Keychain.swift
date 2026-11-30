import Dependencies
import Foundation
import Security
import Sharing

/// The Keychain, for what has to outlive the app.
///
/// Only yes/no flags today (`flag(_:)`, `setFlag(_:_:)`); anything else the app comes to keep
/// here gets methods of its own beside them.
///
/// Deleting the app takes its App Group container and its `UserDefaults` with it, so a fact
/// that has to survive a reinstall cannot live in either. Keychain items stay on the
/// device until it is erased. They are also written synchronizable, so with iCloud Keychain
/// on they follow the Apple ID to a new or erased device; with it off they still stay on
/// this one.
///
/// The two items today are the flags saying whether this person has ever started a first and
/// a second tank (`SharedReaderKey.firstTankStarted`, `.secondTankStarted`), which is what
/// keeps the free tanks to two.
/// The CloudKit-mirrored tank count already carried that across a reinstall, but only with
/// iCloud on and only once the launch restore had answered.
public protocol Keychain: Sendable {
    /// The flag filed under `account`, or `false` when there is none.
    func flag(_ account: String) -> Bool
    /// Sets the flag filed under `account`; `false` removes the item.
    func setFlag(_ account: String, _ value: Bool)
}

public struct KeychainImpl: Keychain {

    /// The Keychain service every item is filed under; the account names the item. Frozen
    /// once shipped: a new name would stop every device finding the items it already holds.
    /// No `.dev` variant is needed, since a build only sees its own app's items.
    static let service = "app.rjlabs.pixfin"

    public init() {}

    public func flag(_ account: String) -> Bool {
        var query = Self.query(account)
        // Either kind: an item written before iCloud Keychain was switched on is local
        // only, and still counts.
        query[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return false }
        return data == Self.yes
    }

    public func setFlag(_ account: String, _ value: Bool) {
        var match = Self.query(account)
        match[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        SecItemDelete(match as CFDictionary)
        // Off is the absence of the item, so clearing a flag is the delete alone.
        guard value else { return }
        var item = Self.query(account)
        item[kSecAttrSynchronizable as String] = kCFBooleanTrue
        // Readable from the first unlock after a restart on, so a launch in the background
        // (a HealthKit delivery) reads it too. Not "this device only", which a
        // synchronizable item cannot be.
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        item[kSecValueData as String] = Self.yes
        SecItemAdd(item as CFDictionary, nil)
    }

    private static let yes = Data([1])

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}

/// A Keychain held in memory, for tests and previews: nothing outlives the process, and a
/// test never reads what a real install or another test wrote.
public final class InMemoryKeychain: Keychain, @unchecked Sendable {

    private let flags = LockIsolated<[String: Bool]>([:])

    public init() {}

    public func flag(_ account: String) -> Bool {
        flags.value[account] ?? false
    }

    public func setFlag(_ account: String, _ value: Bool) {
        flags.withValue { $0[account] = value }
    }
}

#if DEBUG
/// A stand-in Keychain for development builds: a file in the App Group container, so it goes
/// when the app is deleted, as nothing in the real Keychain would.
///
/// A real Keychain item outlives deleting the app, which is the point in a release build and a
/// trap in a development one: a dev build deleted and reinstalled would find the free tanks
/// spent and finish the tour onto the paywall. A UI-test run gets its own container
/// (`AppGroup.containerURL`), so it never reads what a manual run wrote.
public final class MockKeychain: Keychain, @unchecked Sendable {

    private let url: URL
    private let lock = NSLock()

    public init(url: URL = AppGroup.containerURL.appending(path: "keychain.json")) {
        self.url = url
    }

    public func flag(_ account: String) -> Bool {
        lock.withLock { read()[account] ?? false }
    }

    public func setFlag(_ account: String, _ value: Bool) {
        lock.withLock {
            var flags = read()
            flags[account] = value ? true : nil
            guard let data = try? JSONEncoder().encode(flags) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    private func read() -> [String: Bool] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Bool].self, from: data)) ?? [:]
    }
}
#endif

extension DependencyValues {

    public var keychain: any Keychain {
        get { self[KeychainKey.self] }
        set { self[KeychainKey.self] = newValue }
    }

    public enum KeychainKey: DependencyKey {
        // Development builds never touch the real Keychain (`MockKeychain`).
        #if DEBUG
        public static let liveValue: any Keychain = MockKeychain()
        #else
        public static let liveValue: any Keychain = KeychainImpl()
        #endif
        // Computed rather than stored, so every test's dependency cache gets a Keychain of
        // its own and a flag one test sets never reaches the next.
        public static var testValue: any Keychain { InMemoryKeychain() }
        public static var previewValue: any Keychain { InMemoryKeychain() }
    }
}

// MARK: - Shared key

extension SharedReaderKey {
    /// A Bool kept in the Keychain (`Keychain.flag(_:)`), so it survives the app being
    /// deleted and reinstalled. `account` names the item and is frozen once shipped.
    public static func keychainFlag(_ account: String) -> Self where Self == KeychainFlagKey {
        KeychainFlagKey(account: account)
    }
}

/// The strategy behind ``SharedReaderKey/keychainFlag(_:)``: a load reads the item, a save
/// writes it. Nothing else writes the item while the app runs, so there is nothing to
/// subscribe to.
public struct KeychainFlagKey: SharedKey {

    public struct ID: Hashable, Sendable {
        let account: String
    }

    let account: String
    let keychain: any Keychain

    public var id: ID { ID(account: account) }

    init(account: String) {
        @Dependency(\.keychain) var keychain
        self.account = account
        self.keychain = keychain
    }

    public func load(context: LoadContext<Bool>, continuation: LoadContinuation<Bool>) {
        continuation.resume(returning: keychain.flag(account))
    }

    public func subscribe(
        context: LoadContext<Bool>, subscriber: SharedSubscriber<Bool>
    ) -> SharedSubscription {
        SharedSubscription {}
    }

    public func save(_ value: Bool, context: SaveContext, continuation: SaveContinuation) {
        keychain.setFlag(account, value)
        continuation.resume()
    }
}

extension SharedReaderKey where Self == KeychainFlagKey.Default {

    /// Whether this person has ever started a tank, on this device or (with iCloud Keychain)
    /// any device on their Apple ID. Set when a tank is created, at launch for anybody who
    /// started one before this flag existed, and when the launch restore brings a tank count
    /// back. Read with `secondTankStarted` for the free tanks (`PremiumGate.isFreeTankDue`).
    ///
    /// **In the Keychain because a reinstall must not hand out the free tanks again.** The tank
    /// count (`lifetimeTanksStarted`) is mirrored to CloudKit, but comes back only with
    /// iCloud on and only after the launch restore, and nothing in the new-tank flow waits on
    /// that restore. Kept apart from the count rather than written into it: the restore fills
    /// only a count that is still 0, so a 1 written from here would stop the real one coming
    /// back. Only an erased device with iCloud Keychain off forgets it.
    ///
    /// The same key in both build configurations. A development build keeps it in a file in its
    /// App Group container instead of the Keychain (`MockKeychain`), so deleting a dev build
    /// forgets it.
    public static var firstTankStarted: Self {
        Self[.keychainFlag("firstTankStarted"), default: false]
    }

    /// Whether this person has ever started a second tank, kept beside `firstTankStarted` for
    /// the same reason: the first two tanks are free (`PremiumGate.freeTankCount`), and a
    /// reinstall must not hand either out again. Set when a second tank is created, at launch
    /// for anybody whose count already reached two before this flag existed, and when the
    /// launch restore brings back a count of two or more.
    ///
    /// A flag of its own rather than a count in the Keychain: `firstTankStarted` has shipped as
    /// a Bool under its account, and the two flags together count the free tanks spent.
    public static var secondTankStarted: Self {
        Self[.keychainFlag("secondTankStarted"), default: false]
    }
}
