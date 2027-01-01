import AppKit
import SwiftUI

@main
struct SBXApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

private final class TerminalWindow: NSPanel {
    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        close()
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let session = TerminalSession()
    private var panel: TerminalWindow?
    private var outsideClickMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = statusItem.button else { return }

        let icon = NSImage(named: "retro-tv-svgrepo-com.svg")!
        icon.size = NSSize(width: 18, height: 18)
        icon.isTemplate = true
        button.image = icon
        button.setAccessibilityLabel("sbx")
        button.target = self
        button.action = #selector(handleStatusClick(_:))
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    @objc private func handleStatusClick(_ button: NSStatusBarButton) {
        if let event = NSApp.currentEvent,
            event.type == .rightMouseDown || event.modifierFlags.contains(.control)
        {
            panel?.close()
            let menu = NSMenu()
            menu.addItem(withTitle: "Open", action: #selector(openPanel), keyEquivalent: "")
                .target = self
            menu.addItem(
                withTitle: "Quit", action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            ).target = NSApp
            NSMenu.popUpContextMenu(menu, with: event, for: button)
        } else if let panel {
            panel.close()
        } else {
            openPanel()
        }
    }

    @objc private func openPanel() {
        guard let button = statusItem.button, let window = button.window,
            let screen = window.screen
        else { return }

        let content = NSHostingView(rootView: TerminalPanel(session: session))
        let size = content.fittingSize
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let x = min(
            max(anchor.midX - size.width / 2, screen.frame.minX), screen.frame.maxX - size.width)
        let origin = NSPoint(x: x.rounded(), y: anchor.minY - size.height - 4)
        let panel = TerminalWindow(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.delegate = self
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.contentView = content
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak panel] _ in
            panel?.close()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        session.cancelProbe()
    }

    func windowDidResignKey(_ notification: Notification) {
        panel?.close()
    }

    func windowWillClose(_ notification: Notification) {
        panel = nil

        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
    }
}
