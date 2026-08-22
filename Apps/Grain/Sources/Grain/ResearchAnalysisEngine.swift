import Foundation

nonisolated enum ResearchSubjectMode: String, Codable, Sendable {
  case none
  case identifiable
}

nonisolated enum AnalysisTier: String, Codable, CaseIterable, Identifiable, Sendable {
  case essential
  case balanced
  case full

  var id: Self { self }

  var title: String {
    switch self {
    case .essential: "Essential"
    case .balanced: "Balanced"
    case .full: "Full"
    }
  }

  var shortTitle: String { title }

  var downloadSize: String {
    switch self {
    case .essential: "≈3 GB"
    case .balanced: "≈4 GB"
    case .full: "≈6–8 GB"
    }
  }

  var summary: String {
    switch self {
    case .essential:
      "TOPIQ Looks + LPIPS How Close. No face identity check."
    case .balanced:
      "Adds group-aware AdaFace identity protection to Looks + How Close."
    case .full:
      "Adds DISTS audit, DreamSim, group-face identity, and the complete looks stack."
    }
  }
}

nonisolated struct ResearchAnalysisInput: Codable, Sendable, Equatable, Identifiable {
  let id: String
  let path: String

  init(id: String, url: URL) {
    self.id = id
    path = url.path
  }

  init(id: String, path: String) {
    self.id = id
    self.path = path
  }

  var url: URL {
    URL(fileURLWithPath: path)
  }
}

nonisolated struct ResearchAnalysisRequest: Codable, Sendable, Equatable {
  let original: String
  let candidates: [ResearchAnalysisInput]
  let subjectMode: ResearchSubjectMode
  let modelRoot: String
  let tier: AnalysisTier

  init(
    originalURL: URL,
    candidates: [ResearchAnalysisInput],
    subjectMode: ResearchSubjectMode = .none,
    modelRootURL: URL,
    tier: AnalysisTier = .balanced
  ) {
    original = originalURL.path
    self.candidates = candidates
    self.subjectMode = subjectMode
    modelRoot = modelRootURL.path
    self.tier = tier
  }

  init(
    original: String,
    candidates: [ResearchAnalysisInput],
    subjectMode: ResearchSubjectMode = .none,
    modelRoot: String,
    tier: AnalysisTier = .balanced
  ) {
    self.original = original
    self.candidates = candidates
    self.subjectMode = subjectMode
    self.modelRoot = modelRoot
    self.tier = tier
  }

  enum CodingKeys: String, CodingKey {
    case original
    case candidates
    case subjectMode = "subject_mode"
    case modelRoot = "model_root"
    case tier = "analysis_tier"
  }
}

nonisolated struct ResearchPatchRegion: Codable, Sendable, Equatable {
  let x: Double
  let y: Double
  let width: Double
  let height: Double
}

nonisolated struct ResearchAnalysisCandidateResult: Codable, Sendable, Equatable, Identifiable {
  let id: String
  let roundTripDists: Double?
  let worstPatchDists: Double?
  let worstPatch: ResearchPatchRegion?
  let dreamsim: Double?
  let idSim: Double?
  let adaface: Double?
  let lpips: Double?
  let looksIndex: Double?
  let perceptualCloseIndex: Double?
  let identityCloseIndex: Double?
  let closeIndex: Double?
  let overallIndex: Double?
  let fidelityPass: Bool?
  let fidelityWarning: String?
  let faceDetected: Bool
  let originalFaceCount: Int
  let candidateFaceCount: Int
  let facesMatched: Int
  let faceCheckPerformed: Bool
  let faceCheckStatus: String?
  private let faceCountsProvided: Bool
  let topiq: Double?
  let musiq: Double?
  let clipiqa: Double?
  let aspectRatioMatches: Bool
  let rigidAlignmentApplied: Bool
  let topiqPercentile: Double?
  let musiqPercentile: Double?
  let clipiqaPercentile: Double?
  let qualityPercentile: Double?

  init(
    id: String,
    roundTripDists: Double? = nil,
    worstPatchDists: Double? = nil,
    worstPatch: ResearchPatchRegion? = nil,
    dreamsim: Double? = nil,
    idSim: Double? = nil,
    adaface: Double? = nil,
    lpips: Double? = nil,
    looksIndex: Double? = nil,
    perceptualCloseIndex: Double? = nil,
    identityCloseIndex: Double? = nil,
    closeIndex: Double? = nil,
    overallIndex: Double? = nil,
    fidelityPass: Bool? = nil,
    fidelityWarning: String? = nil,
    faceDetected: Bool = false,
    originalFaceCount: Int = 0,
    candidateFaceCount: Int = 0,
    facesMatched: Int = 0,
    faceCheckPerformed: Bool? = nil,
    faceCheckStatus: String? = nil,
    faceCountsProvided: Bool? = nil,
    topiq: Double? = nil,
    musiq: Double? = nil,
    clipiqa: Double? = nil,
    aspectRatioMatches: Bool = false,
    rigidAlignmentApplied: Bool = false,
    topiqPercentile: Double? = nil,
    musiqPercentile: Double? = nil,
    clipiqaPercentile: Double? = nil,
    qualityPercentile: Double? = nil
  ) {
    self.id = id
    self.roundTripDists = roundTripDists
    self.worstPatchDists = worstPatchDists
    self.worstPatch = worstPatch
    self.dreamsim = dreamsim
    self.idSim = idSim
    self.adaface = adaface
    self.lpips = lpips
    self.looksIndex = looksIndex
    self.perceptualCloseIndex = perceptualCloseIndex
    self.identityCloseIndex = identityCloseIndex
    self.closeIndex = closeIndex
    self.overallIndex = overallIndex
    self.fidelityPass = fidelityPass
    self.fidelityWarning = fidelityWarning
    self.faceDetected = faceDetected
    self.originalFaceCount = originalFaceCount
    self.candidateFaceCount = candidateFaceCount
    self.facesMatched = facesMatched
    self.faceCheckStatus = faceCheckStatus
    self.faceCheckPerformed =
      faceCheckPerformed
      ?? (faceDetected
        || adaface != nil
        || originalFaceCount > 0
        || candidateFaceCount > 0
        || facesMatched > 0
        || faceCheckStatus.map(Self.faceStatusImpliesPerformed) == true)
    self.faceCountsProvided =
      faceCountsProvided
      ?? (originalFaceCount > 0 || candidateFaceCount > 0 || facesMatched > 0)
    self.topiq = topiq
    self.musiq = musiq
    self.clipiqa = clipiqa
    self.aspectRatioMatches = aspectRatioMatches
    self.rigidAlignmentApplied = rigidAlignmentApplied
    self.topiqPercentile = topiqPercentile
    self.musiqPercentile = musiqPercentile
    self.clipiqaPercentile = clipiqaPercentile
    self.qualityPercentile = qualityPercentile
  }

  enum CodingKeys: String, CodingKey {
    case id
    case roundTripDists = "roundtrip_dists"
    case worstPatchDists = "worst_patch_dists"
    case worstPatch = "worst_patch"
    case dreamsim
    case idSim = "id_sim"
    case adaface
    case lpips
    case looksIndex = "looks_index"
    case perceptualCloseIndex = "perceptual_close_index"
    case identityCloseIndex = "identity_close_index"
    case closeIndex = "close_index"
    case overallIndex = "overall_index"
    case fidelityPass = "fidelity_pass"
    case fidelityWarning = "fidelity_warning"
    case faceDetected = "face_detected"
    case originalFaceCount = "original_face_count"
    case candidateFaceCount = "candidate_face_count"
    case facesMatched = "faces_matched"
    case faceCheckPerformed = "face_check_performed"
    case faceCheckStatus = "face_check_status"
    case topiq
    case musiq
    case clipiqa
    case aspectRatioMatches = "aspect_ratio_matches"
    case rigidAlignmentApplied = "rigid_alignment_applied"
    case topiqPercentile = "topiq_percentile"
    case musiqPercentile = "musiq_percentile"
    case clipiqaPercentile = "clipiqa_percentile"
    case qualityPercentile = "quality_percentile"
  }

  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    id = try values.decode(String.self, forKey: .id)
    roundTripDists = try values.decodeIfPresent(Double.self, forKey: .roundTripDists)
    worstPatchDists = try values.decodeIfPresent(Double.self, forKey: .worstPatchDists)
    worstPatch = try values.decodeIfPresent(ResearchPatchRegion.self, forKey: .worstPatch)
    dreamsim = try values.decodeIfPresent(Double.self, forKey: .dreamsim)
    idSim = try values.decodeIfPresent(Double.self, forKey: .idSim)
    adaface = try values.decodeIfPresent(Double.self, forKey: .adaface)
    lpips = try values.decodeIfPresent(Double.self, forKey: .lpips)
    looksIndex = try values.decodeIfPresent(Double.self, forKey: .looksIndex)
    perceptualCloseIndex = try values.decodeIfPresent(Double.self, forKey: .perceptualCloseIndex)
    identityCloseIndex = try values.decodeIfPresent(Double.self, forKey: .identityCloseIndex)
    closeIndex = try values.decodeIfPresent(Double.self, forKey: .closeIndex)
    overallIndex = try values.decodeIfPresent(Double.self, forKey: .overallIndex)
    fidelityPass = try values.decodeIfPresent(Bool.self, forKey: .fidelityPass)
    fidelityWarning = try values.decodeIfPresent(String.self, forKey: .fidelityWarning)
    faceCheckStatus = try values.decodeIfPresent(String.self, forKey: .faceCheckStatus)
    faceDetected = try values.decodeIfPresent(Bool.self, forKey: .faceDetected) ?? false
    originalFaceCount = try values.decodeIfPresent(Int.self, forKey: .originalFaceCount) ?? 0
    candidateFaceCount = try values.decodeIfPresent(Int.self, forKey: .candidateFaceCount) ?? 0
    facesMatched = try values.decodeIfPresent(Int.self, forKey: .facesMatched) ?? 0
    let faceEvidence =
      values.contains(.faceDetected)
      || values.contains(.originalFaceCount)
      || values.contains(.candidateFaceCount)
      || values.contains(.facesMatched)
    faceCheckPerformed =
      try values.decodeIfPresent(Bool.self, forKey: .faceCheckPerformed)
      ?? (faceEvidence || faceCheckStatus.map(Self.faceStatusImpliesPerformed) == true)
    faceCountsProvided =
      values.contains(.originalFaceCount)
      && values.contains(.candidateFaceCount)
      && values.contains(.facesMatched)
    topiq = try values.decodeIfPresent(Double.self, forKey: .topiq)
    musiq = try values.decodeIfPresent(Double.self, forKey: .musiq)
    clipiqa = try values.decodeIfPresent(Double.self, forKey: .clipiqa)
    aspectRatioMatches = try values.decodeIfPresent(Bool.self, forKey: .aspectRatioMatches) ?? false
    rigidAlignmentApplied =
      try values.decodeIfPresent(Bool.self, forKey: .rigidAlignmentApplied) ?? false
    topiqPercentile = try values.decodeIfPresent(Double.self, forKey: .topiqPercentile)
    musiqPercentile = try values.decodeIfPresent(Double.self, forKey: .musiqPercentile)
    clipiqaPercentile = try values.decodeIfPresent(Double.self, forKey: .clipiqaPercentile)
    qualityPercentile = try values.decodeIfPresent(Double.self, forKey: .qualityPercentile)
  }

  var roundTripDISTS: Double? { roundTripDists }
  var worstPatchDISTS: Double? { worstPatchDists }
  var faceSetMatches: Bool {
    switch Self.normalizedFaceStatus(faceCheckStatus) {
    case "not_in_pack", "not_applicable", "not_needed":
      return true
    case "model_unavailable", "unavailable", "failed", "error":
      return false
    default:
      break
    }
    guard faceCheckPerformed else { return true }
    guard faceCountsProvided else { return false }
    guard originalFaceCount >= 0, candidateFaceCount >= 0, facesMatched >= 0 else { return false }
    return candidateFaceCount == originalFaceCount && facesMatched == originalFaceCount
  }
  var hasFaithfulnessMetrics: Bool {
    aspectRatioMatches
      && ((roundTripDists != nil && worstPatchDists != nil) || closeIndex != nil || lpips != nil)
  }
  var hasQualityMetrics: Bool {
    qualityPercentile != nil
      || looksIndex != nil
      || topiq != nil
      || musiq != nil
      || clipiqa != nil
  }

  private static func normalizedFaceStatus(_ status: String?) -> String? {
    status?
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
      .replacingOccurrences(of: "-", with: "_")
  }

  private static func faceStatusImpliesPerformed(_ status: String) -> Bool {
    switch normalizedFaceStatus(status) {
    case "not_in_pack", "not_applicable", "not_needed":
      return false
    default:
      return true
    }
  }
}

nonisolated struct ResearchAnalysisResult: Codable, Sendable, Equatable {
  let schemaVersion: Int
  let engine: String
  let candidates: [ResearchAnalysisCandidateResult]

  enum CodingKeys: String, CodingKey {
    case schemaVersion = "schema_version"
    case engine
    case candidates
  }
}

nonisolated struct ResearchAnalysisProgress: Sendable, Equatable {
  let fraction: Double
  let message: String
}

typealias ResearchAnalysisProgressHandler = @Sendable (ResearchAnalysisProgress) async -> Void

nonisolated enum ResearchRanking {
  static func passes(
    _ result: ResearchAnalysisCandidateResult,
    thresholds: FidelityThresholds
  ) -> Bool {
    guard result.aspectRatioMatches, result.faceSetMatches else { return false }
    if result.fidelityPass == false { return false }
    if result.fidelityWarning != nil { return false }

    // Full keeps the DISTS gate when those audit metrics are present. Essential and
    // Balanced intentionally use the smaller LPIPS/indices contract instead.
    if result.roundTripDists != nil || result.worstPatchDists != nil {
      guard
        let mean = result.roundTripDists,
        let worst = result.worstPatchDists,
        mean <= thresholds.meanDistance,
        worst <= thresholds.worstPatchDistance
      else { return false }
      return true
    }

    return result.overallIndex != nil
      && result.looksIndex != nil
      && (result.closeIndex != nil || result.lpips != nil)
  }

  static func rank(
    _ results: [ResearchAnalysisCandidateResult],
    thresholds: FidelityThresholds
  ) -> [ResearchAnalysisCandidateResult] {
    results
      .filter { passes($0, thresholds: thresholds) }
      .sorted { lhs, rhs in
        switch (rankingOverall(lhs), rankingOverall(rhs)) {
        case (let left?, let right?) where left != right:
          return left > right
        case (_?, nil):
          return true
        case (nil, _?):
          return false
        default:
          break
        }
        switch (rankingClose(lhs), rankingClose(rhs)) {
        case (let left?, let right?) where left != right:
          return left > right
        case (_?, nil):
          return true
        case (nil, _?):
          return false
        default:
          break
        }
        // Keep the old percentile tie-breaker for result files produced by the
        // DISTS-era worker, which do not have the new explicit indices.
        switch (lhs.qualityPercentile, rhs.qualityPercentile) {
        case (let left?, let right?) where left != right:
          return left > right
        case (_?, nil):
          return true
        case (nil, _?):
          return false
        default:
          break
        }
        if let left = lhs.worstPatchDists, let right = rhs.worstPatchDists, left != right {
          return left < right
        }
        if let left = lhs.adaface, let right = rhs.adaface, left != right {
          return left > right
        }
        if lhs.adaface != nil, rhs.adaface == nil {
          return true
        }
        if lhs.adaface == nil, rhs.adaface != nil {
          return false
        }
        return lhs.id < rhs.id
      }
  }

  private static func rankingOverall(_ result: ResearchAnalysisCandidateResult) -> Int? {
    if result.overallIndex != nil { return ResearchDisplayScore.overall(result) }
    guard result.closeIndex != nil || result.looksIndex != nil else { return nil }
    return ResearchDisplayScore.overall(result)
  }

  private static func rankingClose(_ result: ResearchAnalysisCandidateResult) -> Int? {
    guard result.closeIndex != nil || result.perceptualCloseIndex != nil || result.lpips != nil
    else {
      return nil
    }
    return ResearchDisplayScore.closeness(result)
  }
}

nonisolated enum ResearchDisplayScore {
  static func closeness(_ result: ResearchAnalysisCandidateResult) -> Int {
    if let closeIndex = result.closeIndex {
      return normalizedIndex(closeIndex)
    }
    if let perceptualCloseIndex = result.perceptualCloseIndex {
      return normalizedIndex(perceptualCloseIndex)
    }
    if let lpips = result.lpips {
      return normalizedIndex(100 * (1 - lpips))
    }
    guard let roundTripDists = result.roundTripDists else { return 0 }
    let value = (100 * (1 - roundTripDists)).rounded()
    return Int(min(100, max(0, value)))
  }

  static func appearance(_ result: ResearchAnalysisCandidateResult) -> Int {
    if let looksIndex = result.looksIndex {
      return normalizedIndex(looksIndex)
    }
    let normalizedValues = [
      result.topiq,
      result.musiq.map { $0 / 100 },
      result.clipiqa,
    ].compactMap { $0 }
    guard !normalizedValues.isEmpty else { return 0 }
    let normalized = normalizedValues.reduce(0, +) / Double(normalizedValues.count)
    return Int(min(100, max(0, (100 * normalized).rounded())))
  }

  static func overall(_ result: ResearchAnalysisCandidateResult) -> Int {
    if let overallIndex = result.overallIndex {
      return normalizedIndex(overallIndex)
    }
    return harmonic(
      looks: appearance(result),
      close: closeness(result)
    )
  }

  private static func normalizedIndex(_ value: Double) -> Int {
    guard value.isFinite else { return 0 }
    return Int(min(100, max(0, value.rounded())))
  }

  private static func harmonic(looks: Int, close: Int) -> Int {
    guard looks > 0, close > 0 else { return 0 }
    let value = 1 / (0.40 / Double(looks) + 0.60 / Double(close))
    return normalizedIndex(value)
  }
}

nonisolated struct ResearchRuntimeCheck: Codable, Sendable, Equatable {
  let schemaVersion: Int
  let modules: [String: String]

  enum CodingKeys: String, CodingKey {
    case schemaVersion = "schema_version"
    case modules
  }
}

nonisolated struct ResearchAnalysisEngineConfiguration: Sendable, Equatable {
  let pythonURL: URL?
  let workerURL: URL?
  let modelRootURL: URL?
  let environment: [String: String]

  init(
    pythonURL: URL? = nil,
    workerURL: URL? = nil,
    modelRootURL: URL? = nil,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) {
    self.pythonURL = pythonURL
    self.workerURL = workerURL
    self.modelRootURL = modelRootURL
    self.environment = environment
  }

  static let `default` = Self()
}

nonisolated struct ResearchAnalysisRuntime: Sendable, Equatable {
  let pythonURL: URL
  let workerURL: URL
}

nonisolated enum ResearchAnalysisError: LocalizedError, Sendable, Equatable {
  case workerNotFound(attempted: [String])
  case pythonNotFound(attempted: [String])
  case requestWriteFailed(String)
  case processLaunchFailed(String)
  case processFailed(exitCode: Int32, output: String)
  case invalidResponse(String)

  var errorDescription: String? {
    switch self {
    case .workerNotFound:
      return "Grain could not find the research analysis worker."
    case .pythonNotFound:
      return "Grain could not find a Python runtime for research analysis."
    case .requestWriteFailed(let message):
      return "Grain could not prepare the research analysis request: \(message)"
    case .processLaunchFailed(let message):
      return "Grain could not start research analysis: \(message)"
    case .processFailed(let exitCode, let output):
      let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
      return detail.isEmpty
        ? "Research analysis failed with exit code \(exitCode)."
        : "Research analysis failed with exit code \(exitCode): \(detail)"
    case .invalidResponse(let message):
      return "Research analysis returned an invalid response: \(message)"
    }
  }
}

nonisolated struct ResearchAnalysisEngine: Sendable {
  let configuration: ResearchAnalysisEngineConfiguration

  init(configuration: ResearchAnalysisEngineConfiguration = .default) {
    self.configuration = configuration
  }

  init(
    pythonURL: URL? = nil,
    workerURL: URL? = nil,
    modelRootURL: URL? = nil,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) {
    configuration = ResearchAnalysisEngineConfiguration(
      pythonURL: pythonURL,
      workerURL: workerURL,
      modelRootURL: modelRootURL,
      environment: environment
    )
  }

  func resolveRuntime() throws -> ResearchAnalysisRuntime {
    let worker = try Self.resolveWorker(configuration: configuration)
    let python = try Self.resolvePython(configuration: configuration, worker: worker)
    return ResearchAnalysisRuntime(pythonURL: python, workerURL: worker)
  }

  func analyze(
    _ request: ResearchAnalysisRequest,
    progress: ResearchAnalysisProgressHandler? = nil
  ) async throws -> ResearchAnalysisResult {
    let configuration = configuration
    return try await Task.detached(priority: .userInitiated) {
      try Task.checkCancellation()
      let runtime = try Self.resolveRuntime(configuration: configuration)
      let urls = [URL(fileURLWithPath: request.original)] + request.candidates.map(\.url)
      return try await Self.withSecurityScopedResources(urls) {
        try await Self.perform(
          request: request,
          runtime: runtime,
          configuration: configuration,
          progress: progress
        )
      }
    }.value
  }

  func analyze(
    originalURL: URL,
    candidates: [ResearchAnalysisInput],
    subjectMode: ResearchSubjectMode = .none,
    modelRootURL: URL? = nil,
    tier: AnalysisTier = .balanced,
    progress: ResearchAnalysisProgressHandler? = nil
  ) async throws -> ResearchAnalysisResult {
    let root =
      modelRootURL
      ?? configuration.modelRootURL
      ?? Self.defaultModelRoot(environment: configuration.environment)
    let request = ResearchAnalysisRequest(
      originalURL: originalURL,
      candidates: candidates,
      subjectMode: subjectMode,
      modelRootURL: root,
      tier: tier
    )
    return try await analyze(request, progress: progress)
  }

  func analyze(
    originalURL: URL,
    candidateURLs: [URL],
    subjectMode: ResearchSubjectMode = .none,
    modelRootURL: URL? = nil,
    tier: AnalysisTier = .balanced,
    progress: ResearchAnalysisProgressHandler? = nil
  ) async throws -> ResearchAnalysisResult {
    let candidates = candidateURLs.enumerated().map { index, url in
      ResearchAnalysisInput(
        id: "candidate-\(index + 1)-\(url.lastPathComponent)",
        url: url
      )
    }
    return try await analyze(
      originalURL: originalURL,
      candidates: candidates,
      subjectMode: subjectMode,
      modelRootURL: modelRootURL,
      tier: tier,
      progress: progress
    )
  }

  func check() async throws -> ResearchRuntimeCheck {
    let configuration = configuration
    return try await Task.detached(priority: .utility) {
      try Task.checkCancellation()
      let runtime = try Self.resolveRuntime(configuration: configuration)
      let data = try await Self.runWorker(
        runtime: runtime,
        arguments: ["--check"],
        configuration: configuration,
        progress: nil
      )
      return try Self.decode(ResearchRuntimeCheck.self, from: data)
    }.value
  }

  private static func perform(
    request: ResearchAnalysisRequest,
    runtime: ResearchAnalysisRuntime,
    configuration: ResearchAnalysisEngineConfiguration,
    progress: ResearchAnalysisProgressHandler?
  ) async throws -> ResearchAnalysisResult {
    let encoder = JSONEncoder()
    let requestData: Data
    do {
      requestData = try encoder.encode(request)
    } catch {
      throw ResearchAnalysisError.requestWriteFailed(error.localizedDescription)
    }

    let requestURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("grain-research-\(UUID().uuidString)", isDirectory: false)
      .appendingPathExtension("json")
    do {
      try requestData.write(to: requestURL, options: .atomic)
    } catch {
      throw ResearchAnalysisError.requestWriteFailed(error.localizedDescription)
    }
    defer { try? FileManager.default.removeItem(at: requestURL) }

    let data = try await runWorker(
      runtime: runtime,
      arguments: [requestURL.path],
      configuration: configuration,
      progress: progress
    )
    return try decode(ResearchAnalysisResult.self, from: data)
  }

  private static func runWorker(
    runtime: ResearchAnalysisRuntime,
    arguments: [String],
    configuration: ResearchAnalysisEngineConfiguration,
    progress: ResearchAnalysisProgressHandler?
  ) async throws -> Data {
    let process = Process()
    let outputPipe = Pipe()
    process.executableURL = runtime.pythonURL
    process.arguments = [runtime.workerURL.path] + arguments
    process.currentDirectoryURL = runtime.workerURL.deletingLastPathComponent()

    var environment = configuration.environment
    environment["PYTHONUNBUFFERED"] = "1"
    process.environment = environment
    process.standardOutput = outputPipe
    process.standardError = outputPipe

    do {
      try process.run()
    } catch {
      throw ResearchAnalysisError.processLaunchFailed(error.localizedDescription)
    }

    var output = Data()
    var pendingLine = Data()
    while true {
      let chunk = outputPipe.fileHandleForReading.availableData
      if chunk.isEmpty { break }
      output.append(chunk)
      pendingLine.append(chunk)

      while let newline = pendingLine.firstIndex(of: 0x0A) {
        let line = pendingLine.prefix(upTo: newline)
        let end = pendingLine.index(after: newline)
        pendingLine.removeSubrange(pendingLine.startIndex..<end)
        if let event = progressEvent(from: line), let progress {
          await progress(event)
        }
      }
    }
    if !pendingLine.isEmpty, let event = progressEvent(from: pendingLine), let progress {
      await progress(event)
    }
    process.waitUntilExit()
    guard process.terminationReason == .exit, process.terminationStatus == 0 else {
      throw ResearchAnalysisError.processFailed(
        exitCode: process.terminationStatus,
        output: String(decoding: output, as: UTF8.self)
      )
    }
    return output
  }

  private static func progressEvent(from line: Data) -> ResearchAnalysisProgress? {
    guard let rendered = String(data: line, encoding: .utf8) else { return nil }
    let parts = rendered.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
    guard
      parts.count == 3,
      parts[0] == "GRAIN_PROGRESS",
      let fraction = Double(parts[1]),
      fraction.isFinite
    else { return nil }
    return ResearchAnalysisProgress(
      fraction: min(1, max(0, fraction)),
      message: String(parts[2]).trimmingCharacters(in: .whitespacesAndNewlines)
    )
  }

  private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    let decoder = JSONDecoder()
    if let value = try? decoder.decode(type, from: data) {
      return value
    }

    let lines = String(decoding: data, as: UTF8.self)
      .split(whereSeparator: \.isNewline)
      .reversed()
    for line in lines {
      guard let lineData = line.data(using: .utf8),
        let value = try? decoder.decode(type, from: lineData)
      else { continue }
      return value
    }

    let preview = String(decoding: data, as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    throw ResearchAnalysisError.invalidResponse(String(preview.prefix(800)))
  }

  private static func resolveRuntime(
    configuration: ResearchAnalysisEngineConfiguration
  ) throws -> ResearchAnalysisRuntime {
    let worker = try resolveWorker(configuration: configuration)
    let python = try resolvePython(configuration: configuration, worker: worker)
    return ResearchAnalysisRuntime(pythonURL: python, workerURL: worker)
  }

  private static func resolveWorker(
    configuration: ResearchAnalysisEngineConfiguration
  ) throws -> URL {
    let candidates = workerCandidates(configuration: configuration)
    if let worker = candidates.first(where: isRegularFile) {
      return worker
    }
    throw ResearchAnalysisError.workerNotFound(attempted: candidates.map(\.path))
  }

  private static func resolvePython(
    configuration: ResearchAnalysisEngineConfiguration,
    worker: URL
  ) throws -> URL {
    let candidates = pythonCandidates(configuration: configuration, worker: worker)
    if let python = candidates.compactMap({
      resolveExecutable($0, environment: configuration.environment)
    }).first {
      return python
    }
    throw ResearchAnalysisError.pythonNotFound(attempted: candidates)
  }

  private static func workerCandidates(
    configuration: ResearchAnalysisEngineConfiguration
  ) -> [URL] {
    var candidates: [URL] = []
    if let workerURL = configuration.workerURL {
      candidates.append(workerURL)
    }
    if let environmentWorker = configuration.environment["GRAIN_ANALYSIS_WORKER"] {
      candidates.append(URL(fileURLWithPath: environmentWorker))
    }

    for bundle in resourceBundles() {
      if let url = bundle.url(
        forResource: "analysis_engine",
        withExtension: "py",
        subdirectory: "Analysis"
      ) {
        candidates.append(url)
      }
      if let resourceURL = bundle.resourceURL {
        candidates.append(resourceURL.appendingPathComponent("Analysis/analysis_engine.py"))
        candidates.append(resourceURL.appendingPathComponent("analysis_engine.py"))
      }
    }

    let sourceFile = URL(fileURLWithPath: #filePath)
    candidates.append(
      sourceFile
        .deletingLastPathComponent()
        .appendingPathComponent("Analysis/analysis_engine.py")
    )

    let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let relativePaths = [
      "Analysis/analysis_engine.py",
      "Apps/Grain/Analysis/analysis_engine.py",
      "Apps/Grain/Sources/Grain/Analysis/analysis_engine.py",
    ]
    candidates.append(contentsOf: relativePaths.map { currentDirectory.appendingPathComponent($0) })
    return uniqueURLs(candidates)
  }

  private static func resourceBundles() -> [Bundle] {
    var bundles: [Bundle] = [Bundle.main]
    var paths: [URL] = []

    if let resourceURL = Bundle.main.resourceURL {
      paths.append(resourceURL.appendingPathComponent("Grain_Grain.bundle"))
    }
    paths.append(Bundle.main.bundleURL.appendingPathComponent("Grain_Grain.bundle"))
    paths.append(
      Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Grain_Grain.bundle"))

    if let executablePath = CommandLine.arguments.first {
      let executableDirectory = URL(fileURLWithPath: executablePath)
        .deletingLastPathComponent()
      paths.append(executableDirectory.appendingPathComponent("Grain_Grain.bundle"))
      paths.append(
        executableDirectory
          .deletingLastPathComponent()
          .appendingPathComponent("Resources/Grain_Grain.bundle")
      )
    }

    for path in paths {
      guard let bundle = Bundle(path: path.path),
        !bundles.contains(where: { $0.bundleURL == bundle.bundleURL })
      else { continue }
      bundles.append(bundle)
    }
    return bundles
  }

  private static func pythonCandidates(
    configuration: ResearchAnalysisEngineConfiguration,
    worker: URL
  ) -> [String] {
    var candidates: [String] = []
    if let pythonURL = configuration.pythonURL {
      candidates.append(pythonURL.path)
    }
    if let environmentPython = configuration.environment["GRAIN_PYTHON"]
      ?? configuration.environment["GRAIN_PYTHON_PATH"]
    {
      candidates.append(environmentPython)
    }
    if let virtualEnvironment = configuration.environment["VIRTUAL_ENV"] {
      candidates.append(contentsOf: [
        URL(fileURLWithPath: virtualEnvironment).appendingPathComponent("bin/python3").path,
        URL(fileURLWithPath: virtualEnvironment).appendingPathComponent("bin/python").path,
      ])
    }

    let home = configuration.environment["HOME"] ?? NSHomeDirectory()
    let installedRuntime = URL(fileURLWithPath: home)
      .appendingPathComponent("Library/Application Support/Grain/Runtime/.venv/bin")
    candidates.append(installedRuntime.appendingPathComponent("python3").path)
    candidates.append(installedRuntime.appendingPathComponent("python").path)

    let directories = [
      worker.deletingLastPathComponent().appendingPathComponent(".venv/bin"),
      worker.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(
        ".venv/bin"),
    ]
    for directory in directories {
      candidates.append(directory.appendingPathComponent("python3").path)
      candidates.append(directory.appendingPathComponent("python").path)
    }

    candidates.append(contentsOf: [
      "/opt/homebrew/bin/python3",
      "/usr/local/bin/python3",
      "/usr/bin/python3",
      "python3",
      "python",
    ])
    return uniqueStrings(candidates)
  }

  private static func resolveExecutable(
    _ value: String,
    environment: [String: String]
  ) -> URL? {
    if value.contains("/") {
      let url = URL(fileURLWithPath: value)
      return isExecutable(url) ? url : nil
    }
    let path = environment["PATH"] ?? "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"
    for directory in path.split(separator: ":") {
      let url = URL(fileURLWithPath: String(directory)).appendingPathComponent(value)
      if isExecutable(url) { return url }
    }
    return nil
  }

  private static func defaultModelRoot(environment: [String: String]) -> URL {
    if let configured = environment["GRAIN_MODEL_ROOT"], !configured.isEmpty {
      return URL(fileURLWithPath: configured)
    }
    let home = environment["HOME"] ?? NSHomeDirectory()
    return URL(fileURLWithPath: home)
      .appendingPathComponent("Library/Application Support/Grain/Models")
  }

  private static func withSecurityScopedResources<T>(
    _ urls: [URL],
    operation: () async throws -> T
  ) async rethrows -> T {
    let unique = uniqueURLs(urls)
    let accessed = unique.map { $0.startAccessingSecurityScopedResource() }
    defer {
      for (url, wasAccessed) in zip(unique, accessed) where wasAccessed {
        url.stopAccessingSecurityScopedResource()
      }
    }
    return try await operation()
  }

  private static func isRegularFile(_ url: URL) -> Bool {
    var isDirectory = ObjCBool(false)
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
      && !isDirectory.boolValue
  }

  private static func isExecutable(_ url: URL) -> Bool {
    FileManager.default.isExecutableFile(atPath: url.path)
  }

  private static func uniqueURLs(_ urls: [URL]) -> [URL] {
    var seen = Set<String>()
    return urls.filter { seen.insert($0.standardizedFileURL.path).inserted }
  }

  private static func uniqueStrings(_ values: [String]) -> [String] {
    var seen = Set<String>()
    return values.filter { seen.insert($0).inserted }
  }
}
