import Foundation
import Testing

@testable import AppDependencies

struct AppInfoTests {

    @Test("deviceName maps known identifiers to marketing names", arguments: [
        ("iPhone16,2", "iPhone 15 Pro Max"),
        ("iPhone17,1", "iPhone 16 Pro"),
        ("iPhone17,5", "iPhone 16e"),
        ("iPhone18,1", "iPhone 17 Pro"),
        ("iPhone18,2", "iPhone 17 Pro Max"),
        ("iPhone18,4", "iPhone Air"),
        ("iPhone12,1", "iPhone 11"),
        ("iPad13,1", "iPad Air (4th generation)"),   // one of a multi-identifier model
        ("iPad13,2", "iPad Air (4th generation)"),
        ("iPad16,6", "iPad Pro 13-inch (M4)"),
        ("iPad15,5", "iPad Air 13-inch (M3)"),
        ("iPad15,7", "iPad (11th generation)"),
    ])
    func mapsKnownIdentifiers(_ identifier: String, _ name: String) {
        #expect(AppInfo.deviceName(forIdentifier: identifier) == name)
    }

    @Test("deviceName returns the raw identifier for unknown devices (never \"Unknown\")")
    func unknownFallsBackToRawCode() {
        #expect(AppInfo.deviceName(forIdentifier: "iPhone99,9") == "iPhone99,9")
    }

    @Test("deviceDescription renders \"Name (code)\" for a known device")
    func descriptionForKnownDevice() {
        let info = AppInfo(
            version: "1.0.0", build: "1", osVersion: "26.0",
            deviceModel: "iPhone16,2", locale: "en_US"
        )
        #expect(info.deviceDescription == "iPhone 15 Pro Max (iPhone16,2)")
    }

    @Test("deviceDescription is the bare code for an unknown device (no redundant parens)")
    func descriptionForUnknownDevice() {
        let info = AppInfo(
            version: "1.0.0", build: "1", osVersion: "26.0",
            deviceModel: "iPhone99,9", locale: "en_US"
        )
        #expect(info.deviceDescription == "iPhone99,9")
    }
}
