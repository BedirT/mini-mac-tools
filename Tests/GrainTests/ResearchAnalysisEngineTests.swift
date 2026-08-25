import Foundation
import Testing

@testable import Grain

@Test func researchRequestUsesPythonWorkerSchema() throws {
  let request = ResearchAnalysisRequest(
    original: "/tmp/original.jpg",
    candidates: [ResearchAnalysisInput(id: "variant-a", path: "/tmp/variant.jpg")],
    subjectMode: .identifiable,
    modelRoot: "/tmp/grain-models",
    tier: .essential
  )

  let data = try JSONEncoder().encode(request)
  let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

  #expect(object["original"] as? String == "/tmp/original.jpg")
  #expect(object["subject_mode"] as? String == "identifiable")
  #expect(object["model_root"] as? String == "/tmp/grain-models")
  #expect(object["analysis_tier"] as? String == "essential")
  let candidates = try #require(object["candidates"] as? [[String: Any]])
  #expect(candidates.first?["id"] as? String == "variant-a")
  #expect(candidates.first?["path"] as? String == "/tmp/variant.jpg")
}

@Test func engineRunsWorkerAndReturnsResearchMetrics() async throws {
  let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("grain-engine-test-\(UUID().uuidString)", isDirectory: true)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }

  let worker = directory.appendingPathComponent("worker.sh")
  let response =
    #"{"schema_version":1,"engine":"DISTS + DreamSim + AdaFace + ID-Sim + TOPIQ-NR + MUSIQ + CLIP-IQA","candidates":[{"id":"variant-a","roundtrip_dists":0.125,"worst_patch_dists":0.31,"worst_patch":{"x":0.25,"y":0.5,"width":0.25,"height":0.25},"dreamsim":0.2,"id_sim":0.08,"adaface":0.96,"face_detected":true,"face_check_performed":true,"original_face_count":2,"candidate_face_count":2,"faces_matched":2,"topiq":0.7,"musiq":0.8,"clipiqa":0.9,"aspect_ratio_matches":true,"rigid_alignment_applied":true,"topiq_percentile":50.0,"musiq_percentile":75.0,"clipiqa_percentile":100.0,"quality_percentile":75.0}]}"#
  let script =
    "#!/bin/sh\nprintf 'GRAIN_PROGRESS\\t0.25\\tLoading core metrics\\n'\nprintf 'GRAIN_PROGRESS\\t0.75\\tScoring candidates\\n'\nprintf '%s\\n' '\(response)'\n"
  try Data(script.utf8).write(to: worker, options: .atomic)
  try FileManager.default.setAttributes(
    [.posixPermissions: NSNumber(value: 0o755)],
    ofItemAtPath: worker.path
  )

  let configuration = ResearchAnalysisEngineConfiguration(
    pythonURL: URL(fileURLWithPath: "/bin/sh"),
    workerURL: worker,
    modelRootURL: directory.appendingPathComponent("models"),
    environment: ["PATH": "/bin:/usr/bin"]
  )
  let engine = ResearchAnalysisEngine(configuration: configuration)
  let progress = ProgressRecorder()
  let result = try await engine.analyze(
    originalURL: directory.appendingPathComponent("original.jpg"),
    candidates: [
      ResearchAnalysisInput(
        id: "variant-a", path: directory.appendingPathComponent("variant.jpg").path)
    ],
    subjectMode: .identifiable,
    tier: .essential
  ) { event in
    await progress.append(event)
  }

  let events = await progress.values
  #expect(
    events == [
      ResearchAnalysisProgress(fraction: 0.25, message: "Loading core metrics"),
      ResearchAnalysisProgress(fraction: 0.75, message: "Scoring candidates"),
    ])

  let candidate = try #require(result.candidates.first)
  #expect(result.schemaVersion == 1)
  #expect(result.engine.contains("DISTS"))
  #expect(candidate.id == "variant-a")
  #expect(candidate.roundTripDISTS == 0.125)
  #expect(candidate.worstPatchDISTS == 0.31)
  #expect(candidate.worstPatch?.x == 0.25)
  #expect(candidate.idSim == 0.08)
  #expect(candidate.adaface == 0.96)
  #expect(candidate.faceDetected)
  #expect(candidate.originalFaceCount == 2)
  #expect(candidate.candidateFaceCount == 2)
  #expect(candidate.facesMatched == 2)
  #expect(candidate.faceCheckPerformed)
  #expect(candidate.qualityPercentile == 75)
}

@Test func missingTierMetricsDecodeAsUnavailableAndDoNotRankAsQuality() throws {
  let data = Data(
    #"{"id":"essential","roundtrip_dists":0.1,"worst_patch_dists":0.2,"aspect_ratio_matches":true}"#
      .utf8
  )
  let candidate = try JSONDecoder().decode(ResearchAnalysisCandidateResult.self, from: data)

  #expect(candidate.roundTripDists == 0.1)
  #expect(candidate.dreamsim == nil)
  #expect(candidate.topiq == nil)
  #expect(candidate.qualityPercentile == nil)
  #expect(!candidate.faceCheckPerformed)
  #expect(
    ResearchRanking.passes(
      candidate,
      thresholds: FidelityThresholds(meanDistance: 0.2, worstPatchDistance: 0.34)
    ))
  #expect(ResearchDisplayScore.closeness(candidate) == 90)
  #expect(ResearchDisplayScore.appearance(candidate) == 0)
  #expect(ResearchDisplayScore.overall(candidate) == 0)
}

@Test func fastCandidateDecodesIndicesAndFaceCheckStatus() throws {
  let data = Data(
    #"{"id":"balanced","lpips":0.21,"looks_index":92.0,"perceptual_close_index":78.0,"identity_close_index":84.0,"close_index":81.0,"overall_index":85.0,"fidelity_pass":true,"fidelity_warning":null,"face_check_status":"passed","face_check_performed":true,"original_face_count":3,"candidate_face_count":3,"faces_matched":3,"aspect_ratio_matches":true}"#
      .utf8
  )
  let candidate = try JSONDecoder().decode(ResearchAnalysisCandidateResult.self, from: data)

  #expect(candidate.lpips == 0.21)
  #expect(candidate.looksIndex == 92)
  #expect(candidate.perceptualCloseIndex == 78)
  #expect(candidate.identityCloseIndex == 84)
  #expect(candidate.closeIndex == 81)
  #expect(candidate.overallIndex == 85)
  #expect(candidate.fidelityPass == true)
  #expect(candidate.fidelityWarning == nil)
  #expect(candidate.faceCheckStatus == "passed")
  #expect(candidate.faceSetMatches)
  #expect(ResearchRanking.passes(candidate, thresholds: FidelityThresholds()))
}

@Test func displayScoresPreferExplicitIndicesAndComputeOverallFallback() {
  let candidate = ResearchAnalysisCandidateResult(
    id: "fast",
    lpips: 0.7,
    looksIndex: 92,
    perceptualCloseIndex: 78,
    identityCloseIndex: 84,
    closeIndex: 81,
    overallIndex: 85,
    aspectRatioMatches: true
  )

  #expect(ResearchDisplayScore.appearance(candidate) == 92)
  #expect(ResearchDisplayScore.closeness(candidate) == 81)
  #expect(ResearchDisplayScore.overall(candidate) == 85)

  let fallback = ResearchAnalysisCandidateResult(
    id: "fallback",
    perceptualCloseIndex: 60,
    topiq: 0.8,
    musiq: 70,
    clipiqa: 0.6,
    aspectRatioMatches: true
  )
  #expect(ResearchDisplayScore.appearance(fallback) == 70)
  #expect(ResearchDisplayScore.closeness(fallback) == 60)
  #expect(ResearchDisplayScore.overall(fallback) == 64)
}

@Test func fastTierGateDoesNotRequireDISTSButRequiresCloseEvidence() {
  let fast = ResearchAnalysisCandidateResult(
    id: "fast",
    lpips: 0.2,
    looksIndex: 90,
    closeIndex: 80,
    overallIndex: 84,
    aspectRatioMatches: true
  )
  let missingClose = ResearchAnalysisCandidateResult(
    id: "missing-close",
    looksIndex: 90,
    overallIndex: 90,
    aspectRatioMatches: true
  )
  let missingLooks = ResearchAnalysisCandidateResult(
    id: "missing-looks",
    lpips: 0.2,
    closeIndex: 80,
    aspectRatioMatches: true
  )
  let explicitlyRejected = ResearchAnalysisCandidateResult(
    id: "explicitly-rejected",
    closeIndex: 95,
    overallIndex: 95,
    fidelityPass: false,
    aspectRatioMatches: true
  )
  let warningOnly = ResearchAnalysisCandidateResult(
    id: "warning-only",
    closeIndex: 95,
    overallIndex: 95,
    fidelityWarning: "content_drift",
    aspectRatioMatches: true
  )

  #expect(ResearchRanking.passes(fast, thresholds: FidelityThresholds()))
  #expect(!ResearchRanking.passes(missingClose, thresholds: FidelityThresholds()))
  #expect(!ResearchRanking.passes(missingLooks, thresholds: FidelityThresholds()))
  #expect(!ResearchRanking.passes(explicitlyRejected, thresholds: FidelityThresholds()))
  #expect(!ResearchRanking.passes(warningOnly, thresholds: FidelityThresholds()))
}

@Test func faceCheckFailuresFailClosedButNotInPackPasses() {
  let notInPack = ResearchAnalysisCandidateResult(
    id: "not-in-pack",
    looksIndex: 85,
    closeIndex: 80,
    overallIndex: 82,
    faceCheckStatus: "not_in_pack",
    aspectRatioMatches: true
  )
  let unavailable = ResearchAnalysisCandidateResult(
    id: "unavailable",
    looksIndex: 85,
    closeIndex: 80,
    overallIndex: 82,
    faceCheckStatus: "model_unavailable",
    aspectRatioMatches: true
  )
  let failed = ResearchAnalysisCandidateResult(
    id: "failed",
    looksIndex: 85,
    closeIndex: 80,
    overallIndex: 82,
    faceCheckStatus: "failed",
    aspectRatioMatches: true
  )

  #expect(ResearchRanking.passes(notInPack, thresholds: FidelityThresholds()))
  #expect(!ResearchRanking.passes(unavailable, thresholds: FidelityThresholds()))
  #expect(!ResearchRanking.passes(failed, thresholds: FidelityThresholds()))
}

@Test func performedFaceCheckWithoutCountsFailsClosed() throws {
  let data = Data(
    #"{"id":"missing-counts","close_index":80.0,"face_check_status":"passed","face_check_performed":true,"aspect_ratio_matches":true}"#
      .utf8
  )
  let candidate = try JSONDecoder().decode(ResearchAnalysisCandidateResult.self, from: data)

  #expect(!candidate.faceSetMatches)
  #expect(!ResearchRanking.passes(candidate, thresholds: FidelityThresholds()))
}

@Test func configuredRuntimeWinsOverDiscovery() throws {
  let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("grain-runtime-test-\(UUID().uuidString)", isDirectory: true)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }

  let worker = directory.appendingPathComponent("analysis.py")
  let python = directory.appendingPathComponent("python")
  try Data("worker".utf8).write(to: worker)
  try Data("python".utf8).write(to: python)
  try FileManager.default.setAttributes(
    [.posixPermissions: NSNumber(value: 0o755)],
    ofItemAtPath: python.path
  )

  let engine = ResearchAnalysisEngine(
    pythonURL: python,
    workerURL: worker,
    environment: [:]
  )
  let runtime = try engine.resolveRuntime()

  #expect(runtime.workerURL == worker)
  #expect(runtime.pythonURL == python)
}

@Test func researchRankingGatesBeforeQualityAndUsesDocumentedTieBreakers() {
  let faithful = researchResult(id: "faithful", mean: 0.12, worst: 0.25, quality: 60, adaface: 0.8)
  let hallucinated = researchResult(
    id: "hallucinated", mean: 0.42, worst: 0.55, quality: 100, adaface: 0.99)
  let saferPatch = researchResult(
    id: "safer-patch", mean: 0.13, worst: 0.20, quality: 60, adaface: 0.7)

  let ranked = ResearchRanking.rank(
    [faithful, hallucinated, saferPatch],
    thresholds: FidelityThresholds(meanDistance: 0.20, worstPatchDistance: 0.34)
  )

  #expect(ranked.map(\.id) == ["safer-patch", "faithful"])
}

@Test func researchRankingUsesOverallThenCloseBeforeLegacyTieBreakers() {
  let lower = ResearchAnalysisCandidateResult(
    id: "lower",
    looksIndex: 60,
    closeIndex: 90,
    overallIndex: 70,
    aspectRatioMatches: true
  )
  let higher = ResearchAnalysisCandidateResult(
    id: "higher",
    looksIndex: 95,
    closeIndex: 75,
    overallIndex: 85,
    aspectRatioMatches: true
  )
  let sameOverallHigherClose = ResearchAnalysisCandidateResult(
    id: "same-overall-higher-close",
    looksIndex: 82,
    closeIndex: 88,
    overallIndex: 85,
    aspectRatioMatches: true
  )

  let ranked = ResearchRanking.rank(
    [lower, higher, sameOverallHigherClose],
    thresholds: FidelityThresholds()
  )

  #expect(ranked.map(\.id) == ["same-overall-higher-close", "higher", "lower"])
}

@Test func analysisTierSummariesDescribeTheFastPipeline() {
  #expect(AnalysisTier.essential.summary.contains("TOPIQ"))
  #expect(AnalysisTier.essential.summary.contains("LPIPS"))
  #expect(AnalysisTier.essential.summary.contains("No face"))
  #expect(AnalysisTier.balanced.summary.contains("AdaFace"))
  #expect(AnalysisTier.balanced.summary.contains("group"))
  #expect(AnalysisTier.full.summary.contains("DISTS"))
  #expect(AnalysisTier.essential.downloadSize == "≈3 GB")
  #expect(AnalysisTier.balanced.downloadSize == "≈4 GB")
}

@Test func displayScoresRemainAbsoluteWithOnlyTwoCandidates() {
  let enhanced = researchResult(
    id: "enhanced", mean: 0.225317, worst: 0.329411, quality: 100, adaface: 0.8725,
    topiq: 0.617379, musiq: 72.6147, clipiqa: 0.727951)
  let alternate = researchResult(
    id: "alternate", mean: 0.157771, worst: 0.257730, quality: 0, adaface: 0.9317,
    topiq: 0.543035, musiq: 65.4657, clipiqa: 0.657029)

  #expect(ResearchDisplayScore.closeness(enhanced) == 77)
  #expect(ResearchDisplayScore.closeness(alternate) == 84)
  #expect(ResearchDisplayScore.appearance(enhanced) == 69)
  #expect(ResearchDisplayScore.appearance(alternate) == 62)
}

@Test func fidelityGateRejectsAddedOrMissingFacesInAGroup() {
  let missingFace = researchResult(
    id: "missing-face", mean: 0.05, worst: 0.08, quality: 100, adaface: 0.99,
    originalFaces: 4, candidateFaces: 3, facesMatched: 3)

  #expect(
    !ResearchRanking.passes(
      missingFace, thresholds: FidelityThresholds(meanDistance: 0.20, worstPatchDistance: 0.34)
    ))
}

private func researchResult(
  id: String,
  mean: Double,
  worst: Double,
  quality: Double,
  adaface: Double?,
  topiq: Double = 0.5,
  musiq: Double = 50,
  clipiqa: Double = 0.5,
  originalFaces: Int? = nil,
  candidateFaces: Int? = nil,
  facesMatched: Int? = nil
) -> ResearchAnalysisCandidateResult {
  ResearchAnalysisCandidateResult(
    id: id,
    roundTripDists: mean,
    worstPatchDists: worst,
    worstPatch: ResearchPatchRegion(x: 0, y: 0, width: 0.2, height: 0.2),
    dreamsim: 0.1,
    idSim: nil,
    adaface: adaface,
    faceDetected: adaface != nil,
    originalFaceCount: originalFaces ?? (adaface == nil ? 0 : 1),
    candidateFaceCount: candidateFaces ?? (adaface == nil ? 0 : 1),
    facesMatched: facesMatched ?? (adaface == nil ? 0 : 1),
    topiq: topiq,
    musiq: musiq,
    clipiqa: clipiqa,
    aspectRatioMatches: true,
    rigidAlignmentApplied: false,
    topiqPercentile: quality,
    musiqPercentile: quality,
    clipiqaPercentile: quality,
    qualityPercentile: quality
  )
}

private actor ProgressRecorder {
  private(set) var values: [ResearchAnalysisProgress] = []

  func append(_ value: ResearchAnalysisProgress) {
    values.append(value)
  }
}
