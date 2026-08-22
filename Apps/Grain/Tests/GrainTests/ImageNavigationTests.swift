import CoreGraphics
import Testing

@testable import Grain

@Test func trackpadMagnificationClampsTheSupportedZoomRange() {
  #expect(ImageNavigation.magnified(zoom: 1, by: 0.5) == 1.5)
  #expect(ImageNavigation.magnified(zoom: 40, by: 1) == 64)
  #expect(ImageNavigation.magnified(zoom: 1.2, by: -0.9) == 1)
}

@Test func trackpadScrollPansOnlyInsideTheZoomedImageBounds() {
  let viewport = CGSize(width: 400, height: 300)

  #expect(
    ImageNavigation.panned(
      from: .zero, by: CGSize(width: 40, height: -30), zoom: 1, viewport: viewport)
      == .zero)
  #expect(
    ImageNavigation.panned(
      from: .zero, by: CGSize(width: 500, height: -500), zoom: 2, viewport: viewport)
      == CGSize(width: 200, height: -150))
}
