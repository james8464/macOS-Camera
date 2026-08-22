import AppKit
import SwiftUI
import XCTest
@testable import Camera

@MainActor
final class CameraControlsAccessibilityTests: XCTestCase {
    func testCameraSelectorExposesOneExplicitMenuButton() {
        let menu = CameraSelectorMenu(
            currentDeviceName: "Front Camera",
            devices: [
                CameraSelectionOption(id: "front", name: "Front Camera"),
                CameraSelectionOption(id: "desk", name: "Desk Camera")
            ],
            selectDevice: { _ in }
        )
        let hostingView = NSHostingView(rootView: menu)
        hostingView.frame = NSRect(x: 0, y: 0, width: 220, height: 60)
        let window = NSWindow(
            contentRect: hostingView.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        window.orderFront(nil)
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        defer { window.orderOut(nil) }

        let menuButtons = accessibilityDescendants(of: hostingView)
            .filter { $0.accessibilityRole() == .menuButton }
        let treeDescription = accessibilityDescendants(of: hostingView).map {
            "\($0.accessibilityRole()?.rawValue ?? "nil"): \($0.accessibilityLabel() ?? "nil")"
        }.joined(separator: " | ")

        XCTAssertEqual(menuButtons.count, 1, treeDescription)
        XCTAssertEqual(
            menuButtons.first?.accessibilityLabel(),
            "Front Camera",
            treeDescription
        )
    }

    private func accessibilityDescendants(of element: NSAccessibilityProtocol) -> [NSAccessibilityProtocol] {
        var seen: Set<ObjectIdentifier> = []

        func visit(_ candidate: NSAccessibilityProtocol) -> [NSAccessibilityProtocol] {
            let identifier = ObjectIdentifier(candidate as AnyObject)
            guard seen.insert(identifier).inserted else { return [] }

            var children = (candidate.accessibilityChildren() ?? [])
                .compactMap { $0 as? NSAccessibilityProtocol }
            if let view = candidate as? NSView {
                children.append(contentsOf: view.subviews)
            }
            return [candidate] + children.flatMap(visit)
        }

        return visit(element)
    }
}
