import Dependencies
import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// A snapshot of the running environment, appended to outgoing support emails
/// so we can triage bug reports without a back-and-forth. All fields are
/// non-PII (no account, no location, no device name) — just the app build and
/// the OS/hardware/locale that shape most reproducibility questions.
///
/// Modeled as a value dependency so the composed email body is deterministic
/// in tests: override `\.appInfo` with a fixed struct and the body is exact.
public struct AppInfo: Equatable, Sendable {

    /// Marketing version, e.g. "1.2.0" (`CFBundleShortVersionString`).
    public var version: String
    /// Build number, e.g. "42" (`CFBundleVersion`).
    public var build: String
    /// OS version, e.g. "26.0".
    public var osVersion: String
    /// Hardware model identifier, e.g. "iPhone16,2".
    public var deviceModel: String
    /// Current locale identifier, e.g. "en_US".
    public var locale: String

    public init(
        version: String,
        build: String,
        osVersion: String,
        deviceModel: String,
        locale: String
    ) {
        self.version = version
        self.build = build
        self.osVersion = osVersion
        self.deviceModel = deviceModel
        self.locale = locale
    }
}

extension AppInfo {

    /// Reads the live environment. Foundation + Darwin only (no UIKit), so it
    /// compiles for every platform this package targets.
    public static var current: AppInfo {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"

        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"

        return AppInfo(
            version: version,
            build: build,
            osVersion: osVersion,
            deviceModel: hardwareModelIdentifier(),
            locale: Locale.current.identifier
        )
    }

    /// The `hw.machine` identifier (e.g. "iPhone16,2"). On the simulator we read
    /// the simulated device from the environment so it reports the real model
    /// instead of the host arch.
    private static func hardwareModelIdentifier() -> String {
        #if targetEnvironment(simulator)
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
           !simulated.isEmpty {
            return simulated
        }
        #endif
        #if canImport(Darwin)
        var systemInfo = utsname()
        uname(&systemInfo)
        let identifier = Mirror(reflecting: systemInfo.machine).children.reduce(into: "") { partial, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            partial.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.isEmpty ? "—" : identifier
        #else
        return "—"
        #endif
    }

    /// A human-readable device line for support: the marketing name plus the raw
    /// identifier, e.g. "iPhone 15 Pro Max (iPhone16,2)". Devices not in the
    /// table (e.g. hardware newer than this build) fall back to the bare
    /// identifier — never a useless "Unknown", and always something support can
    /// look up.
    public var deviceDescription: String {
        let name = Self.deviceName(forIdentifier: deviceModel)
        return name == deviceModel ? deviceModel : "\(name) (\(deviceModel))"
    }

    /// Maps an `hw.machine` identifier to its Apple marketing name. Returns the
    /// identifier unchanged when it isn't recognized, so a stale table degrades
    /// to the raw code rather than to "Unknown".
    public static func deviceName(forIdentifier identifier: String) -> String {
        switch identifier {
        // iPhone
        case "iPhone12,1": return "iPhone 11"
        case "iPhone12,3": return "iPhone 11 Pro"
        case "iPhone12,5": return "iPhone 11 Pro Max"
        case "iPhone12,8": return "iPhone SE (2nd generation)"
        case "iPhone13,1": return "iPhone 12 mini"
        case "iPhone13,2": return "iPhone 12"
        case "iPhone13,3": return "iPhone 12 Pro"
        case "iPhone13,4": return "iPhone 12 Pro Max"
        case "iPhone14,4": return "iPhone 13 mini"
        case "iPhone14,5": return "iPhone 13"
        case "iPhone14,2": return "iPhone 13 Pro"
        case "iPhone14,3": return "iPhone 13 Pro Max"
        case "iPhone14,6": return "iPhone SE (3rd generation)"
        case "iPhone14,7": return "iPhone 14"
        case "iPhone14,8": return "iPhone 14 Plus"
        case "iPhone15,2": return "iPhone 14 Pro"
        case "iPhone15,3": return "iPhone 14 Pro Max"
        case "iPhone15,4": return "iPhone 15"
        case "iPhone15,5": return "iPhone 15 Plus"
        case "iPhone16,1": return "iPhone 15 Pro"
        case "iPhone16,2": return "iPhone 15 Pro Max"
        case "iPhone17,3": return "iPhone 16"
        case "iPhone17,4": return "iPhone 16 Plus"
        case "iPhone17,1": return "iPhone 16 Pro"
        case "iPhone17,2": return "iPhone 16 Pro Max"
        case "iPhone17,5": return "iPhone 16e"
        case "iPhone18,3": return "iPhone 17"
        case "iPhone18,4": return "iPhone Air"
        case "iPhone18,1": return "iPhone 17 Pro"
        case "iPhone18,2": return "iPhone 17 Pro Max"
        case "iPhone18,5": return "iPhone 17e"

        // iPad
        case "iPad12,1", "iPad12,2":                         return "iPad (9th generation)"
        case "iPad13,18", "iPad13,19":                       return "iPad (10th generation)"
        case "iPad15,7", "iPad15,8":                         return "iPad (11th generation)"
        case "iPad13,1", "iPad13,2":                         return "iPad Air (4th generation)"
        case "iPad13,16", "iPad13,17":                       return "iPad Air (5th generation)"
        case "iPad14,8", "iPad14,9":                         return "iPad Air 11-inch (M2)"
        case "iPad14,10", "iPad14,11":                       return "iPad Air 13-inch (M2)"
        case "iPad15,3", "iPad15,4":                         return "iPad Air 11-inch (M3)"
        case "iPad15,5", "iPad15,6":                         return "iPad Air 13-inch (M3)"
        case "iPad14,1", "iPad14,2":                         return "iPad mini (6th generation)"
        case "iPad16,1", "iPad16,2":                         return "iPad mini (A17 Pro)"
        case "iPad13,4", "iPad13,5", "iPad13,6", "iPad13,7": return "iPad Pro 11-inch (3rd generation)"
        case "iPad14,3", "iPad14,4":                         return "iPad Pro 11-inch (4th generation)"
        case "iPad16,3", "iPad16,4":                         return "iPad Pro 11-inch (M4)"
        case "iPad13,8", "iPad13,9", "iPad13,10", "iPad13,11": return "iPad Pro 12.9-inch (5th generation)"
        case "iPad14,5", "iPad14,6":                         return "iPad Pro 12.9-inch (6th generation)"
        case "iPad16,5", "iPad16,6":                         return "iPad Pro 13-inch (M4)"

        // Simulator (when the env-var lookup above is unavailable)
        case "i386", "x86_64", "arm64": return "Simulator"

        default: return identifier
        }
    }
}

extension DependencyValues {

    public var appInfo: AppInfo {
        get { self[AppInfoKey.self] }
        set { self[AppInfoKey.self] = newValue }
    }

    public enum AppInfoKey: DependencyKey {
        public static let liveValue = AppInfo.current
        // Deterministic fixture so reducer/snapshot tests that read the
        // composed email body don't depend on the host's actual build/OS.
        public static let testValue = AppInfo(
            version: "1.0.0",
            build: "1",
            osVersion: "26.0.0",
            deviceModel: "test-device",
            locale: "en_US"
        )
    }
}
