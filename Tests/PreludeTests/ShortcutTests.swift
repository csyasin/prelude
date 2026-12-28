import AppKit
import AVFAudio
import XCTest
@testable import Prelude

final class ShortcutTests: XCTestCase {
    func testBundledActivationSoundPreservesAuraDurationAndStereo() throws {
        let url = try XCTUnwrap(ActivationSound.resourceURL)
        let file = try AVAudioFile(forReading: url)
        let duration = Double(file.length) / file.processingFormat.sampleRate
        XCTAssertEqual(duration, 0.475, accuracy: 0.001)
        XCTAssertEqual(file.processingFormat.channelCount, 2)
    }

    @MainActor
    func testActivationSoundPreferenceIsIndependentOfShortcut() throws {
        let domain = "PreludeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let settings = ShortcutSettings(defaults: defaults, preview: true)
        XCTAssertTrue(settings.activationSoundEnabled)
        settings.activationSoundEnabled = false
        try settings.setLeader(Leader(key: "f18", modifiers: []))
        let reloaded = ShortcutSettings(defaults: defaults, preview: true)
        XCTAssertFalse(reloaded.activationSoundEnabled)
        reloaded.activationSoundEnabled = true
        XCTAssertTrue(ShortcutSettings(defaults: defaults, preview: true).activationSoundEnabled)
    }

    func testDefaultAndSpecialKeyLabels() {
        XCTAssertEqual(Leader().display, "⌃Space")
        XCTAssertEqual(Leader().accessibilityDisplay, "⌃ 空格键")
        let tab = Leader(key: "tab", modifiers: [.option, .shift])
        XCTAssertEqual(tab.display, "⌥⇧⇥")
        XCTAssertEqual(tab.accessibilityDisplay, "⌥⇧ Tab 键")
        XCTAssertEqual(tab.modifierFlags, [.option, .shift])
        XCTAssertEqual(Leader(key: "f20", modifiers: []).display, "F20")
    }

    @MainActor
    func testStoredPreferencesRoundTripAndInvalidShortcutDoesNotOverwrite() throws {
        let domain = "PreludeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let settings = ShortcutSettings(defaults: defaults, preview: true)
        let custom = Leader(key: "f18", modifiers: [])
        try settings.setLeader(custom)
        settings.continuous = .shift
        for bad in [Leader(key: "a", modifiers: []), Leader(key: ",", modifiers: [.command]),
                    Leader(key: "x", modifiers: [.control, .control]), Leader(key: "unknown")] {
            XCTAssertThrowsError(try settings.setLeader(bad))
            XCTAssertEqual(settings.leader, custom)
        }
        let reloaded = ShortcutSettings(defaults: defaults, preview: true)
        XCTAssertEqual(reloaded.leader, custom)
        XCTAssertEqual(reloaded.continuous, .shift)
        XCTAssertTrue(reloaded.custom)
        try reloaded.setLeader(nil)
        XCTAssertFalse(reloaded.custom)
        XCTAssertEqual(reloaded.leader, Leader())
        XCTAssertNil(defaults.object(forKey: "Prelude.activationHotkey.key"))
        XCTAssertNil(defaults.object(forKey: "Prelude.activationHotkey.modifiers"))
    }

    @MainActor
    func testStoredCommandCommaCannotOverridePreferences() throws {
        let domain = "PreludeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(",", forKey: "Prelude.activationHotkey.key")
        defaults.set(["command"], forKey: "Prelude.activationHotkey.modifiers")
        let settings = ShortcutSettings(defaults: defaults, preview: true)
        XCTAssertFalse(settings.custom)
        XCTAssertEqual(settings.leader, Leader())
    }
}
