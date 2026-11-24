import Dependencies
import Foundation
import Sharing
import Testing

@testable import AppDependencies

/// The Keychain-backed `@Shared` key, over the in-memory store every test gets: a write is
/// read back by a later `Shared` on the same key, as a relaunch reads what the last run wrote,
/// and clearing a flag reads as false.
struct KeychainTests {

    @Test("a flag written through the key is read back, and clears")
    func flagRoundTrips() {
        let store = InMemoryKeychain()
        withDependencies {
            $0.keychain = store
        } operation: {
            #expect(Shared(wrappedValue: false, .keychainFlag("test-flag")).wrappedValue == false)

            Shared(wrappedValue: false, .keychainFlag("test-flag")).withLock { $0 = true }
            #expect(store.flag("test-flag"))

            Shared(wrappedValue: false, .keychainFlag("test-flag")).withLock { $0 = false }
            #expect(!store.flag("test-flag"))
        }
    }

    @Test("flags are kept apart by name")
    func flagsAreKeptApart() {
        let store = InMemoryKeychain()
        store.setFlag("one", true)
        #expect(store.flag("one"))
        #expect(!store.flag("two"))
    }
}
