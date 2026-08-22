import AppKit
import SwiftUI

enum ImageNavigation {
  nonisolated static let maximumZoom = 64.0

  nonisolated static func magnified(zoom: Double, by magnification: Double) -> Double {
    min(maximumZoom, max(1, zoom * (1 + magnification)))
  }

  nonisolated static func panned(
    from pan: CGSize, by delta: CGSize, zoom: Double, viewport: CGSize
  ) -> CGSize {
    guard zoom > 1 else { return .zero }
    let limit = CGSize(
      width: viewport.width * (zoom - 1) / 2,
      height: viewport.height * (zoom - 1) / 2)
    return CGSize(
      width: min(limit.width, max(-limit.width, pan.width + delta.width)),
      height: min(limit.height, max(-limit.height, pan.height + delta.height)))
  }
}

struct TrackpadNavigationView: NSViewRepresentable {
  let zoom: Double
  let onMagnify: (Double) -> Void
  let onScroll: (CGSize) -> Void

  func makeNSView(context: Context) -> TrackpadEventView {
    TrackpadEventView()
  }

  func updateNSView(_ view: TrackpadEventView, context: Context) {
    view.zoom = zoom
    view.onMagnify = onMagnify
    view.onScroll = onScroll
  }
}

final class TrackpadEventView: NSView {
  var zoom = 1.0
  var onMagnify: ((Double) -> Void)?
  var onScroll: ((CGSize) -> Void)?
  private var eventMonitor: Any?

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if let eventMonitor {
      NSEvent.removeMonitor(eventMonitor)
      self.eventMonitor = nil
    }
    guard window != nil else { return }
    eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.magnify, .scrollWheel]) {
      [weak self] event in
      guard let self, self.contains(event) else { return event }
      switch event.type {
      case .magnify:
        self.onMagnify?(event.magnification)
        return nil
      case .scrollWheel where self.zoom > 1:
        self.onScroll?(
          CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
        return nil
      default:
        return event
      }
    }
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  private func contains(_ event: NSEvent) -> Bool {
    guard event.window === window else { return false }
    return bounds.contains(convert(event.locationInWindow, from: nil))
  }
}
