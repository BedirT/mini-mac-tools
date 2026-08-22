import AppKit
import Foundation
import Testing

@testable import Grain

@MainActor
@Test func selectedAnalysisPackPersistsAcrossModelInstances() {
  let suite = "GrainTests.AnalysisPreferences.\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suite)!
  defer { defaults.removePersistentDomain(forName: suite) }
  let preferences = AnalysisPreferences(defaults: defaults)

  #expect(GrainModel(preferences: preferences).analysisTier == nil)
  preferences.save(.full)
  #expect(GrainModel(preferences: preferences).analysisTier == .full)
  preferences.save(.balanced)
  #expect(GrainModel(preferences: preferences).analysisTier == .balanced)
}

@MainActor
@Test func clearingImagesKeepsTheSelectedAnalysisPack() {
  let suite = "GrainTests.AnalysisPreferences.\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suite)!
  defer { defaults.removePersistentDomain(forName: suite) }
  let preferences = AnalysisPreferences(defaults: defaults)
  preferences.save(.essential)
  let model = GrainModel(preferences: preferences)

  model.removeAll()

  #expect(model.analysisTier == .essential)
  #expect(GrainModel(preferences: preferences).analysisTier == .essential)
}

@MainActor
@Test func anUnknownSavedPackReturnsToFirstRunChoice() {
  let suite = "GrainTests.AnalysisPreferences.\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suite)!
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set("retired-pack", forKey: "grain.analysisTier")

  #expect(GrainModel(preferences: AnalysisPreferences(defaults: defaults)).analysisTier == nil)
}

@MainActor
@Test func importingImagesWaitsForAnExplicitOriginalChoice() async throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
    "grain-original-choice-\(UUID().uuidString)", isDirectory: true)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }

  let bitmap = try #require(
    NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0))
  let png = try #require(bitmap.representation(using: .png, properties: [:]))
  let original = directory.appendingPathComponent("old-source.png")
  let enhanced = directory.appendingPathComponent("enhanced.png")
  try png.write(to: original)
  try png.write(to: enhanced)

  let model = GrainModel()
  await model.load([original, enhanced])

  #expect(model.images.count == 2)
  #expect(model.originalID == nil)
  #expect(model.keeperID == nil)
  #expect(!model.isBusy)
  #expect(model.status == "Choose the original image. Analysis has not started.")
}
