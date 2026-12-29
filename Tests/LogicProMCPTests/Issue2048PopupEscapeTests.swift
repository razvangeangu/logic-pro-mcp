import ApplicationServices
import Foundation
import Testing
@testable import LogicProMCP

/// #2048: on Creator Studio 13.0.1 a Send menu stays open after AXCancel, and Escape closes it.
struct Issue2048PopupEscapeTests {
    private final class FakeMenu: @unchecked Sendable {
        let b = FakeAXRuntimeBuilder()
        let control: AXUIElement, mixer: AXUIElement, menu: AXUIElement
        var cancelCloses = false, escapeCloses = true
        var windowsBefore: [Int]? = [], windowsWhileOpen: [Int]? = [7]
        private(set) var cancels = 0, escapes: [Int] = []
        private var open = false

        init() {
            control = b.element(1); mixer = b.element(2); menu = b.element(3)
            b.setRole(mixer, kAXLayoutAreaRole as String)
            b.setRole(menu, kAXMenuRole as String)
            b.setChildren(menu, [])
            show(false)
        }

        private func show(_ shown: Bool) {
            open = shown
            b.setChildren(mixer, shown ? [menu] : [])
        }

        func runtime() -> AXHelpers.Runtime {
            var runtime = b.makeAXRuntime(setAttributeHandler: nil, performActionHandler: { [self] element, action in
                if CFEqual(element, control) { show(true) }
                if CFEqual(element, menu), action == kAXCancelAction as String {
                    cancels += 1
                    if cancelCloses { show(false) }
                }
                return true
            })
            runtime.popupMenuWindows = { [self] _ in open ? windowsWhileOpen : windowsBefore }
            runtime.escapePopupMenu = { [self] _, window in
                escapes.append(window)
                if escapeCloses { show(false) }
            }
            return runtime
        }
    }

    private let timing = AccessibilityChannel.MixerPopupTiming(popup: 0.1, landing: 0.1, poll: 0.01)

    private func close(_ fake: FakeMenu) async throws -> Bool {
        let runtime = fake.runtime()
        let popup = try #require(await AccessibilityChannel.MixerPopup.open(
            fake.control, in: [fake.mixer], timing: timing, runtime: runtime))
        return await popup.close(timing: timing, runtime: runtime)
    }

    @Test("Escape closes a menu that AXCancel leaves open, once and for its own window")
    func escapeAfterCancel() async throws {
        let fake = FakeMenu()
        let closed = try await close(fake)
        #expect(closed)
        #expect(fake.cancels == 1)
        #expect(fake.escapes == [7])
    }

    @Test("no Escape when AXCancel closes the menu")
    func cancelIsEnough() async throws {
        let fake = FakeMenu()
        fake.cancelCloses = true
        let closed = try await close(fake)
        #expect(closed)
        #expect(fake.escapes.isEmpty)
    }

    @Test("no Escape when the menu's window cannot be told apart", arguments: [
        ([4], [7]), (nil, [7]), ([], [4, 7]), ([], []), ([], nil),
    ] as [([Int]?, [Int]?)])
    func escapeNeedsOneKnownWindow(before: [Int]?, open: [Int]?) async throws {
        let fake = FakeMenu()
        (fake.windowsBefore, fake.windowsWhileOpen) = (before, open)
        let closed = try await close(fake)
        #expect(!closed)
        #expect(fake.escapes.isEmpty)
    }

    @Test("a menu that Escape leaves open too is not reported as closed")
    func escapeDoesNothing() async throws {
        let fake = FakeMenu()
        fake.escapeCloses = false
        let closed = try await close(fake)
        #expect(!closed)
        #expect(fake.escapes == [7])
    }
}
