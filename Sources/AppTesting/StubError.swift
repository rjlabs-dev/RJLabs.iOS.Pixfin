import Foundation

/// A trivial error type for stubbing failure paths in tests.
public enum StubError: Error, Equatable, Sendable {
    case boom
}
