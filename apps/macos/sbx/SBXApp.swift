import AppKit
import SwiftUI

@main
struct SBXApp: App {
  var body: some Scene {
    MenuBarExtra {
      Text("sbx")
      Divider()
      Button("Quit") {
        NSApplication.shared.terminate(nil)
      }
      .keyboardShortcut("q")
    } label: {
      Image(systemName: "gearshape.2")
        .accessibilityLabel("sbx")
    }
  }
}
