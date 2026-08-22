import Foundation
import XCTest
@testable import Camera

final class SaveDirectoryAccessTests: XCTestCase {
    func testScopeDecisionUsesBookmarkOnlyForFilesInsideResolvedDirectory() {
        let directory = URL(fileURLWithPath: "/tmp/CameraTestFolder", isDirectory: true)
        let capture = directory.appendingPathComponent("IMG_001.heic")
        let otherCapture = URL(fileURLWithPath: "/tmp/OtherFolder/IMG_002.heic")

        XCTAssertEqual(
            SaveDirectoryAccess.scope(
                for: capture,
                directoryURL: directory,
                requiresSecurityScope: true
            ),
            .bookmarked(directory)
        )
        XCTAssertEqual(
            SaveDirectoryAccess.scope(
                for: otherCapture,
                directoryURL: directory,
                requiresSecurityScope: true
            ),
            .unavailable
        )
        XCTAssertEqual(
            SaveDirectoryAccess.scope(
                for: capture,
                directoryURL: directory,
                requiresSecurityScope: false
            ),
            .notRequired
        )
    }

    func testBookmarkScopeBalancesSuccessfulAccessAroundOperation() {
        let directory = URL(fileURLWithPath: "/tmp/CameraTestFolder", isDirectory: true)
        var events: [String] = []

        let result = SaveDirectoryAccess.perform(
            scope: .bookmarked(directory),
            startAccessing: { url in
                XCTAssertEqual(url, directory)
                events.append("start")
                return true
            },
            stopAccessing: { url in
                XCTAssertEqual(url, directory)
                events.append("stop")
            },
            operation: {
                events.append("operation")
                return 42
            }
        )

        XCTAssertEqual(result.value, 42)
        XCTAssertEqual(result.disposition, .granted)
        XCTAssertTrue(result.disposition.canConfirmFileAbsence)
        XCTAssertEqual(events, ["start", "operation", "stop"])
    }

    func testFailedScopeStartStillAttemptsOperationWithoutStoppingOrConfirmingAbsence() {
        let directory = URL(fileURLWithPath: "/tmp/CameraTestFolder", isDirectory: true)
        var events: [String] = []

        let result = SaveDirectoryAccess.perform(
            scope: .bookmarked(directory),
            startAccessing: { _ in
                events.append("start")
                return false
            },
            stopAccessing: { _ in
                events.append("stop")
            },
            operation: {
                events.append("operation")
                return false
            }
        )

        XCTAssertFalse(result.value)
        XCTAssertEqual(result.disposition, .unavailable)
        XCTAssertFalse(result.disposition.canConfirmFileAbsence)
        XCTAssertEqual(events, ["start", "operation"])
    }

    func testSuccessfulScopeStopsWhenOperationThrows() {
        enum ExpectedError: Error { case failed }
        let directory = URL(fileURLWithPath: "/tmp/CameraTestFolder", isDirectory: true)
        var stopCount = 0

        XCTAssertThrowsError(
            try SaveDirectoryAccess.perform(
                scope: .bookmarked(directory),
                startAccessing: { _ in true },
                stopAccessing: { _ in stopCount += 1 },
                operation: { throw ExpectedError.failed }
            ) as SaveDirectoryAccessResult<Void>
        )
        XCTAssertEqual(stopCount, 1)
    }
}
