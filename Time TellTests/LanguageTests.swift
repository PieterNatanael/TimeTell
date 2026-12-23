//
//  LanguageTests.swift
//  Time TellTests
//
//  The app speaks and shows eleven languages: the spoken phrases and the
//  voice have to be in the same one.
//

import XCTest
import AVFoundation
@testable import Time_Tell

final class LanguageTests: XCTestCase {

    private let translations = ["id", "es", "de", "fr", "it", "nl", "pt-BR", "ja", "ko", "zh-Hans"]

    func testSpokenDurationsFollowTheLanguage() {
        XCTAssertEqual(TimerManager.spokenPhrase(for: 90, language: "en"), "1 minute and 30 seconds")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 90, language: "de"), "1 Minute und 30 Sekunden")
        XCTAssertEqual(TimerManager.spokenPhrase(for: 90, language: "es"), "1 minuto y 30 segundos")
        for language in translations {
            let phrase = TimerManager.spokenPhrase(for: 3690, language: language) ?? ""
            XCTAssertFalse(phrase.isEmpty, language)
            XCTAssertFalse(phrase.contains("minute and"), language)
        }
        XCTAssertNil(TimerManager.spokenPhrase(for: 0, language: "de"))
    }

    func testVoiceMatchesTheLanguageNotThePhone() {
        XCTAssertEqual(SpeechVoice.voiceCode(for: "en", phone: "en-GB"), "en-GB")
        XCTAssertEqual(SpeechVoice.voiceCode(for: "en", phone: "de-DE"), "en-US")
        XCTAssertEqual(SpeechVoice.voiceCode(for: "es", phone: "es-MX"), "es-MX")
        XCTAssertEqual(SpeechVoice.voiceCode(for: "de", phone: "en-US"), "de-DE")
        XCTAssertEqual(SpeechVoice.voiceCode(for: "pt-BR", phone: "en-US"), "pt-BR")
        // Mandarin text is never read by a Cantonese voice.
        XCTAssertEqual(SpeechVoice.voiceCode(for: "zh-Hans", phone: "zh-HK"), "zh-CN")
        XCTAssertFalse(SpeechVoice.speaks("zh-HK", language: "zh-Hans"))
        XCTAssertTrue(SpeechVoice.speaks("zh-TW", language: "zh-Hans"))
        XCTAssertFalse(SpeechVoice.speaks("en-US", language: "ja"))
    }

    func testEveryLanguageHasItsOwnStrings() throws {
        for language in translations {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), language)
            let bundle = try XCTUnwrap(Bundle(path: path))
            XCTAssertNotEqual(bundle.localizedString(forKey: "Settings", value: nil, table: nil), "Settings", language)
            XCTAssertNotEqual(bundle.localizedString(forKey: "%lld rounds", value: nil, table: nil), "%lld rounds", language)
        }
    }
}
