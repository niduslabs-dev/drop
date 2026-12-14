import Foundation
import Testing

@testable import DropApp

@MainActor
@Suite struct PreferencesTests {
    @Test func fasterZipInstallsIsOffUntilTurnedOnAndStays() throws {
        let suite = "dev.niduslabs.drop.preferences-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        #expect(!preferences.fasterZipInstalls)
        preferences.fasterZipInstalls = true
        #expect(Preferences(defaults: defaults).fasterZipInstalls)
    }
}
