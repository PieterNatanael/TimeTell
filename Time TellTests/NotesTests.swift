//
//  NotesTests.swift
//  Time TellTests
//
//  Notes keep their date across launches, say "Today"/"Yesterday",
//  ignore blank input, and a delete can be undone.
//

import XCTest
@testable import Time_Tell

final class NotesTests: XCTestCase {

    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "NotesTests")
        defaults.removePersistentDomain(forName: "NotesTests")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "NotesTests")
        super.tearDown()
    }

    /// Notes saved by earlier versions look like this; their date and id
    /// must survive loading instead of becoming "now".
    func testSavedDateAndIdSurviveLoading() throws {
        let tenDaysAgo = Date().addingTimeInterval(-10 * 86_400)
        let json = """
        [{"id":"11111111-1111-1111-1111-111111111111","text":"hello","realized":true,\
        "timestamp":\(tenDaysAgo.timeIntervalSinceReferenceDate)}]
        """
        defaults.set(Data(json.utf8), forKey: "SavedWorries")

        let note = try XCTUnwrap(WorryViewModel(defaults: defaults).notes.first)
        XCTAssertEqual(note.id.uuidString, "11111111-1111-1111-1111-111111111111")
        XCTAssertEqual(note.timestamp.timeIntervalSinceReferenceDate,
                       tenDaysAgo.timeIntervalSinceReferenceDate, accuracy: 0.001)
        XCTAssertTrue(note.realized)
        XCTAssertEqual(note.text, "hello")
    }

    func testNotesKeepTheirDateAfterSaveAndReload() throws {
        let model = WorryViewModel(defaults: defaults)
        model.addNote("first")
        let saved = try XCTUnwrap(model.notes.first)

        let reloaded = try XCTUnwrap(WorryViewModel(defaults: defaults).notes.first)
        XCTAssertEqual(reloaded, saved)
    }

    func testAgeLabels() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 9))!
        func note(daysBack: Int, hour: Int) -> Worry {
            let day = calendar.date(byAdding: .day, value: -daysBack, to: now)!
            return Worry(text: "x", timestamp: calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!)
        }

        XCTAssertEqual(note(daysBack: 0, hour: 7).ageLabel(now: now, calendar: calendar), "Today")
        // Written late last night: "Yesterday", even though it's under 24 hours.
        XCTAssertEqual(note(daysBack: 1, hour: 23).ageLabel(now: now, calendar: calendar), "Yesterday")
        XCTAssertEqual(note(daysBack: 3, hour: 12).ageLabel(now: now, calendar: calendar), "3 days ago")
    }

    func testBlankNotesAreNotSavedAndTextIsTrimmed() {
        let model = WorryViewModel(defaults: defaults)
        XCTAssertFalse(model.addNote("   \n "))
        XCTAssertTrue(model.notes.isEmpty)

        XCTAssertTrue(model.addNote("  Buy milk  "))
        XCTAssertEqual(model.notes.map(\.text), ["Buy milk"])
    }

    func testDeleteCanBeUndoneInPlace() {
        let model = WorryViewModel(defaults: defaults)
        ["a", "b", "c"].forEach { model.addNote($0) }
        let b = model.notes[1]

        model.delete(b)
        XCTAssertEqual(model.notes.map(\.text), ["a", "c"])
        XCTAssertEqual(WorryViewModel(defaults: defaults).notes.map(\.text), ["a", "c"], "delete is saved")

        model.undoDelete()
        XCTAssertEqual(model.notes.map(\.text), ["a", "b", "c"])
        XCTAssertNil(model.recentlyDeleted)
        XCTAssertEqual(WorryViewModel(defaults: defaults).notes.map(\.text), ["a", "b", "c"], "undo is saved")
    }

    func testUndoExpiresOnlyForItsOwnNote() {
        let model = WorryViewModel(defaults: defaults)
        ["a", "b"].forEach { model.addNote($0) }
        let a = model.notes[0], b = model.notes[1]

        model.delete(a)
        model.delete(b)
        model.clearUndo(for: a.id)   // the first Undo timing out
        XCTAssertEqual(model.recentlyDeleted?.note, b, "the newer Undo is still offered")
        model.clearUndo(for: b.id)
        XCTAssertNil(model.recentlyDeleted)
    }
}
