import XCTest

final class AppGroupTests: XCTestCase {
    private let requested = "group.example.tasks"
    private let renamed = "group.example.tasks.TEAM000000"

    func testRenamedGroupComesBeforeTheRequestedOne() {
        XCTAssertEqual(
            AppGroup.candidates(requested: requested, fromTool: ["group.other", renamed], fromProfile: [renamed]),
            [renamed, requested, "group.other"]
        )
    }

    func testOrderDoesNotDependOnTheSource() {
        XCTAssertEqual(
            AppGroup.candidates(requested: requested, fromTool: [renamed, "group.b", "group.a"], fromProfile: []),
            AppGroup.candidates(requested: requested, fromTool: [], fromProfile: ["group.a", renamed, "group.b"])
        )
    }

    func testRequestedGroupIsUsedWhenNothingElseIsKnown() {
        XCTAssertEqual(AppGroup.candidates(requested: requested, fromTool: [], fromProfile: []), [requested])
    }

    func testReadsGroupsFromAProfileEnvelope() throws {
        let plist = try PropertyListSerialization.data(
            fromPropertyList: ["Entitlements": ["com.apple.security.application-groups": [renamed]]],
            format: .xml, options: 0)
        let envelope = Data([0x30, 0x82, 0x00, 0xFF]) + plist + Data([0x00, 0xA0, 0xFF])
        XCTAssertEqual(AppGroup.groups(inProfile: envelope), [renamed])
    }

    func testBrokenProfileGivesNoGroups() {
        XCTAssertEqual(AppGroup.groups(inProfile: Data("<?xml broken".utf8)), [])
        XCTAssertEqual(AppGroup.groups(inProfile: Data()), [])
    }
}
