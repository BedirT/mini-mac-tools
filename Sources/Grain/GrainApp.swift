import SwiftUI

@main
struct GrainApp: App {
  var body: some Scene {
    WindowGroup {
      ContentView()
        .frame(minWidth: 920, minHeight: 620)
    }
    .defaultSize(width: 1180, height: 800)
    .commands {
      CommandGroup(replacing: .newItem) {}
    }
  }
}
