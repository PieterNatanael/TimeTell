//
//  VoiceTests.swift
//  Time TellTests
//
//  Speaking speed is free; choosing a voice is a Supporter extra and
//  falls back to the default voice when support ends or the voice is gone.
//

import XCTest
import AVFoundation
@testable import Time_Tell

final class VoiceTests: XCTestCase {

    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "VoiceTests")
        defaults.removePersistentDomain(forName: "VoiceTests")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "VoiceTests")
        super.tearDown()
    }

    func testSpeedIsFreeAndDefaultsToNormal() {
        XCTAssertEqual(SpeechVoice.utterance("x", defaults: defaults).rate, AVSpeechUtteranceDefaultSpeechRate)

        defaults.set(SpeechSpeed.slower.rawValue, forKey: SpeechSpeed.storageKey)
        defaults.set(false, forKey: SubscriptionManager.supporterDefaultsKey)
        XCTAssertEqual(SpeechVoice.utterance("x", defaults: defaults).rate, SpeechSpeed.slower.rate)
        XCTAssertLessThan(SpeechSpeed.slower.rate, SpeechSpeed.normal.rate)
        XCTAssertGreaterThan(SpeechSpeed.faster.rate, SpeechSpeed.normal.rate)
    }

    func testChosenVoiceNeedsSupporter() throws {
        let other = try XCTUnwrap(
            SpeechVoice.choices().first { $0.identifier != SpeechVoice.defaultVoice?.identifier },
            "this simulator has no second English voice")
        defaults.set(other.identifier, forKey: SpeechVoice.storageKey)

        defaults.set(false, forKey: SubscriptionManager.supporterDefaultsKey)
        XCTAssertEqual(SpeechVoice.utterance("x", defaults: defaults).voice?.identifier,
                       SpeechVoice.defaultVoice?.identifier, "not a Supporter: default voice")

        defaults.set(true, forKey: SubscriptionManager.supporterDefaultsKey)
        XCTAssertEqual(SpeechVoice.utterance("x", defaults: defaults).voice?.identifier, other.identifier)
    }

    func testDeletedVoiceFallsBackToDefault() {
        defaults.set("com.example.voice.gone", forKey: SpeechVoice.storageKey)
        defaults.set(true, forKey: SubscriptionManager.supporterDefaultsKey)
        XCTAssertEqual(SpeechVoice.utterance("x", defaults: defaults).voice?.identifier,
                       SpeechVoice.defaultVoice?.identifier)
    }

    func testChoicesAreEnglishWithoutJokeVoices() {
        let voices = SpeechVoice.choices()
        XCTAssertFalse(voices.isEmpty)
        for voice in voices {
            XCTAssertTrue(voice.language.hasPrefix("en"), voice.identifier)
            XCTAssertFalse(voice.identifier.contains("speech.synthesis.voice"), voice.identifier)
            XCTAssertFalse(voice.identifier.contains("eloquence"), voice.identifier)
        }
    }
}
