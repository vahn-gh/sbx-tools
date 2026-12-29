import AppKit
import SwiftUI

@main
struct SBXApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            TerminalPanel()
        } label: {
            Image(systemName: "gearshape.2")
                .accessibilityLabel("sbx")
        }
        .menuBarExtraStyle(.window)
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // MenuBarExtra owns primary clicks. Only intercept secondary clicks on its button.
        NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { event in
            var view = event.window?.contentView?.hitTest(event.locationInWindow)

            while let current = view, !(current is NSStatusBarButton) {
                view = current.superview
            }

            guard let button = view as? NSStatusBarButton else {
                return event
            }

            Self.showContextMenu(for: button, event: event)

            return nil
        }
    }

    private static func showContextMenu(for button: NSStatusBarButton, event: NSEvent) {
        let menu = NSMenu()
        menu.addItem(
            withTitle: "Open", action: #selector(NSButton.performClick(_:)), keyEquivalent: ""
        ).target = button
        menu.addItem(
            withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
        ).target = NSApp
        NSMenu.popUpContextMenu(menu, with: event, for: button)
    }
}
