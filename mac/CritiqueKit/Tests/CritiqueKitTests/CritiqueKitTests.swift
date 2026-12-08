import XCTest
@testable import CritiqueKit

final class SummaryDecodingTests: XCTestCase {
    func testDecodesTodaySummaryJSON() throws {
        // The contract of issue #23, plus a key the model does not know and a habit with no emoji.
        let json = """
        {
          "xp": 2300, "level": 5, "progress": 0.75, "new_key": true,
          "habits": [
            {"id": "6f1c4c7e-0000-4000-8000-000000000001", "name": "Read", "emoji": "📚", "done_today": false, "streak": 9},
            {"id": "6f1c4c7e-0000-4000-8000-000000000002", "name": "Walk", "emoji": null, "done_today": true, "streak": 0}
          ],
          "tasks": [{"id": "6f1c4c7e-0000-4000-8000-0000000000b1", "title": "Plan the week", "status": "todo", "position": 0}]
        }
        """
        let summary = try JSONDecoder().decode(Summary.self, from: Data(json.utf8))

        XCTAssertEqual(summary.xp, 2300)
        XCTAssertEqual(summary.level, 5)
        XCTAssertEqual(summary.progress, 0.75)
        XCTAssertEqual(summary.habits.map(\.name), ["Read", "Walk"])
        XCTAssertEqual(summary.habits[0].emoji, "📚")
        XCTAssertNil(summary.habits[1].emoji)
        XCTAssertTrue(summary.habits[1].doneToday)
        XCTAssertEqual(summary.habits[0].streak, 9)
        XCTAssertEqual(summary.tasks.first?.title, "Plan the week")
    }

    func testDecodesEmptyLists() throws {
        let json = #"{"xp": 0, "level": 1, "progress": 0, "habits": [], "tasks": []}"#
        let summary = try JSONDecoder().decode(Summary.self, from: Data(json.utf8))
        XCTAssertEqual(summary.habits, [])
        XCTAssertEqual(summary.tasks, [])
    }
}

final class TitleCheckTests: XCTestCase {
    func testTrimsTitle() throws {
        XCTAssertEqual(try Critique.checkedTitle("  Plan the week \n"), "Plan the week")
    }

    func testRejectsEmptyTitle() {
        XCTAssertThrowsError(try Critique.checkedTitle(" \n\t ")) { error in
            XCTAssertEqual(error as? CritiqueError, .invalidTitle("Enter a title."))
        }
    }

    func testAcceptsTitleOf200Characters() throws {
        XCTAssertEqual(try Critique.checkedTitle(String(repeating: "a", count: 200)).count, 200)
    }

    func testRejectsTitleLongerThan200Characters() {
        XCTAssertThrowsError(try Critique.checkedTitle(String(repeating: "a", count: 201)))
    }

    func testCountsCodePointsLikePostgres() {
        // "👍🏽" is one Swift character but two code points, so 101 of them are 202 for char_length.
        XCTAssertThrowsError(try Critique.checkedTitle(String(repeating: "👍🏽", count: 101)))
    }
}

final class DayStringTests: XCTestCase {
    func testUsesTheGivenTimeZone() throws {
        let instant = Date(timeIntervalSince1970: 1_795_987_800) // 2026-11-29 21:30 UTC
        XCTAssertEqual(Critique.dayString(instant, timeZone: try XCTUnwrap(TimeZone(identifier: "UTC"))), "2026-11-29")
        XCTAssertEqual(Critique.dayString(instant, timeZone: try XCTUnwrap(TimeZone(identifier: "Europe/Tallinn"))), "2026-11-29")
        XCTAssertEqual(Critique.dayString(instant, timeZone: try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))), "2026-11-30")
    }
}
