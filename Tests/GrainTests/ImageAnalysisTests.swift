import Testing

@testable import Grain

@Test func identicalPixelsHaveNoStructuralDistance() {
  let pixels = Array(repeating: Double(128), count: 16 * 16)

  let result = StructuralMetrics.compare(pixels, pixels, width: 16, height: 16, patchSize: 8)

  #expect(abs(result.meanDistance) < 0.000_001)
  #expect(abs(result.worstPatchDistance) < 0.000_001)
}

@Test func aLocalizedChangeAppearsInTheWorstPatch() {
  let original = Array(repeating: Double(100), count: 24 * 24)
  var changed = original
  for y in 16..<24 {
    for x in 16..<24 {
      changed[(y * 24) + x] = (x + y).isMultiple(of: 2) ? 0 : 255
    }
  }

  let result = StructuralMetrics.compare(original, changed, width: 24, height: 24, patchSize: 8)

  #expect(result.meanDistance > 0)
  #expect(result.worstPatchDistance > result.meanDistance)
  #expect(result.worstPatch.x == 16)
  #expect(result.worstPatch.y == 16)
}

@Test func rankingGatesFidelityBeforeDetail() {
  let faithful = CandidateScore(
    id: "faithful", meanDistance: 0.08, worstPatchDistance: 0.12, detailScore: 35
  )
  let sharpHallucination = CandidateScore(
    id: "invented", meanDistance: 0.25, worstPatchDistance: 0.41, detailScore: 99
  )
  let faithfulButSofter = CandidateScore(
    id: "softer", meanDistance: 0.09, worstPatchDistance: 0.15, detailScore: 20
  )

  let ranked = FidelityRanking.ranked(
    [sharpHallucination, faithfulButSofter, faithful],
    thresholds: .init(meanDistance: 0.20, worstPatchDistance: 0.34)
  )

  #expect(ranked.map(\.id) == ["faithful", "softer"])
}

@Test func outputNameDoesNotOverwriteTheKeeper() {
  #expect(MetadataTransfer.outputFilename(for: "portrait.jpeg") == "portrait-with-metadata.jpeg")
  #expect(MetadataTransfer.outputFilename(for: "portrait") == "portrait-with-metadata")
}
