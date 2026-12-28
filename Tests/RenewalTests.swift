import XCTest

final class RenewalTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)
    private let noon = ClockTime(hour: 12, minute: 0)!
    private let night = ClockTime(hour: 22, minute: 0)!

    func testTheLaterDayCounts() {
        XCTAssertNil(Renewal.end(signedUntil: nil, renewedOn: today))
        XCTAssertEqual(Renewal.end(signedUntil: today + 2, renewedOn: nil), today + 2)
        XCTAssertEqual(Renewal.end(signedUntil: today + 2, renewedOn: today), today + 7)
        // A new version was installed after the last renewal.
        XCTAssertEqual(Renewal.end(signedUntil: today + 7, renewedOn: today - 5), today + 7)
    }

    func testThreeEveningsBeforeTheEnd() {
        XCTAssertEqual(Renewal.reminderDays(end: today + 7, today: today, now: noon), [today + 4, today + 5, today + 6])
        XCTAssertEqual(Renewal.reminderDays(end: today + 3, today: today, now: noon), [today, today + 1, today + 2])
        XCTAssertEqual(Renewal.reminderDays(end: today + 3, today: today, now: night), [today + 1, today + 2])
        XCTAssertEqual(Renewal.reminderDays(end: today - 1, today: today, now: noon), [])
    }

    func testReadsTheDayInsideASignature() throws {
        let date = (today + 5).date()
        let plist = try PropertyListSerialization.data(fromPropertyList: ["ExpirationDate": date], format: .xml, options: 0)
        XCTAssertEqual(Renewal.signedUntil(Data([0x30, 0x82, 0xFF]) + plist + Data([0x00, 0xA0])), today + 5)
        XCTAssertNil(Renewal.signedUntil(Data("nothing".utf8)))
    }

    func testLinks() throws {
        XCTAssertTrue(Renewal.isDone(try XCTUnwrap(Renewal.link)))
        let run = try XCTUnwrap(Renewal.run)
        XCTAssertEqual(run.scheme, "shortcuts")
        let items = URLComponents(url: run, resolvingAgainstBaseURL: false)?.queryItems
        XCTAssertEqual(items?.first?.value, Renewal.shortcut)
        XCTAssertEqual(items?.last?.value, "hamesimot://renewed")
    }

    func testTheCircleCountsDownToTheEnd() {
        XCTAssertEqual(Renewal.countdown(end: today + 2, today: today), [today, today + 1, today + 2, today + 3])
        XCTAssertEqual(Renewal.countdown(end: today - 3, today: today), [today])
        XCTAssertEqual(Renewal.countdown(end: nil, today: today), [today])
        // A paid account signs for a year.
        XCTAssertEqual(Renewal.countdown(end: today + 365, today: today).count, 9)

        XCTAssertEqual(Renewal.part(end: today + 7, today: today), 1)
        XCTAssertEqual(Renewal.part(end: today, today: today), 0)
        XCTAssertEqual(Renewal.part(end: today - 2, today: today), 0)
        XCTAssertEqual(Renewal.part(end: today + 365, today: today), 1)
    }

    func testATapOnTheCircleRecordsNothing() throws {
        let show = try XCTUnwrap(Renewal.show)
        XCTAssertTrue(Renewal.isShow(show))
        XCTAssertFalse(Renewal.isDone(show))
        XCTAssertFalse(Renewal.isShow(try XCTUnwrap(Renewal.link)))
    }

    func testIsNotTakenForATask() {
        let id = "renewal-\(today.iso)"
        XCTAssertTrue(Renewal.isRenewal(id))
        XCTAssertFalse(Reminders.isOver(id, AppData()))
    }
}
