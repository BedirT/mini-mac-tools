import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

struct LoadedImage: Identifiable {
  let id = UUID()
  let url: URL
  let image: NSImage
  let width: Int
  let height: Int
  let byteCount: Int64
  let metadata: MetadataSummary
  var analysis: ImageAnalysis?
  var researchAnalysis: ResearchAnalysisCandidateResult?

  var name: String { url.lastPathComponent }
}

enum ComparisonView: String, CaseIterable, Identifiable {
  case grid = "Grid"
  case flicker = "Flicker"
  case difference = "Diff"
  case pair = "Pair"
  case scores = "Scores"

  var id: Self { self }

  var symbol: String {
    switch self {
    case .grid: "square.grid.2x2"
    case .flicker: "arrow.left.arrow.right"
    case .difference: "circle.lefthalf.filled"
    case .pair: "rectangle.split.2x1"
    case .scores: "chart.bar.xaxis"
    }
  }
}

@MainActor
@Observable
final class GrainModel {
  private let preferences: AnalysisPreferences
  var images: [LoadedImage] = []
  var originalID: UUID?
  var keeperID: UUID?
  var view: ComparisonView = .grid
  var zoom = 1.0
  var showingMetadata = false
  var showingMethodology = false
  var showingTransferConfirmation = false
  var flickerShowsKeeper = false
  var isBusy = false
  var status = "Drop the original and its variants"
  var errorMessage: String?
  var thresholds = FidelityThresholds()
  var researchEngineName: String?
  var researchFailure: String?
  var runtimePreparationMessage: String?
  var runtimePreparationProgress = 0.0
  var runtimePreparationFailure: String?
  var analysisTier: AnalysisTier?

  init(preferences: AnalysisPreferences = AnalysisPreferences()) {
    self.preferences = preferences
    analysisTier = preferences.selectedTier
  }

  var original: LoadedImage? { images.first { $0.id == originalID } }
  var keeper: LoadedImage? { images.first { $0.id == keeperID } }
  var candidates: [LoadedImage] { images.filter { $0.id != originalID } }

  var rankedCandidateIDs: [UUID] {
    let rankedResearchIDs = ResearchRanking.rank(
      candidates.compactMap(\.researchAnalysis),
      thresholds: thresholds
    ).map(\.id)
    let imageIDsByResearchID = Dictionary(
      uniqueKeysWithValues: candidates.compactMap { image in
        image.researchAnalysis.map { ($0.id, image.id) }
      }
    )
    return rankedResearchIDs.compactMap { imageIDsByResearchID[$0] }
  }

  var recommendedID: UUID? { rankedCandidateIDs.first }

  var canTransfer: Bool {
    guard let original, let keeper else { return false }
    return original.id != keeper.id && original.metadata.count > 0
  }

  func load(_ urls: [URL]) async {
    guard !isBusy else {
      status = "Finish the current analysis before changing the image set"
      return
    }
    let uniqueURLs = urls.filter { url in !images.contains { $0.url == url } }
    guard !uniqueURLs.isEmpty else { return }
    isBusy = true
    status = "Reading \(uniqueURLs.count) image\(uniqueURLs.count == 1 ? "" : "s")…"

    var added: [LoadedImage] = []
    for url in uniqueURLs {
      let accessed = url.startAccessingSecurityScopedResource()
      defer { if accessed { url.stopAccessingSecurityScopedResource() } }
      guard let image = NSImage(contentsOf: url) else { continue }
      do {
        let size = try ImageAnalyzer.dimensions(at: url)
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        added.append(
          LoadedImage(
            url: url,
            image: image,
            width: size.width,
            height: size.height,
            byteCount: Int64(values.fileSize ?? 0),
            metadata: MetadataTransfer.summary(at: url)
          )
        )
      } catch {
        errorMessage = error.localizedDescription
      }
    }

    images.append(contentsOf: added)
    if originalID == nil {
      keeperID = nil
      isBusy = false
      status = "Choose the original image. Analysis has not started."
      return
    }
    if keeperID == nil || keeperID == originalID {
      keeperID = images.first(where: { $0.id != originalID })?.id
    }
    await analyzeCandidates()
  }

  func setOriginal(_ id: UUID) async {
    guard !isBusy, originalID != id else { return }
    let oldOriginal = originalID
    originalID = id
    if keeperID == nil || keeperID == id {
      keeperID = oldOriginal ?? images.first(where: { $0.id != id })?.id
    }
    await analyzeCandidates(refreshNative: true)
  }

  func analyzeCandidates(refreshNative: Bool = false) async {
    guard let original else {
      isBusy = false
      return
    }
    isBusy = true
    researchFailure = nil
    runtimePreparationFailure = nil
    researchEngineName = nil
    for index in images.indices {
      if refreshNative { images[index].analysis = nil }
      images[index].researchAnalysis = nil
    }
    status = "Preparing native previews for \(original.name)…"
    let originalURL = original.url
    let work = candidates.map { ($0.id, $0.url) }

    for (id, candidateURL) in work {
      if !refreshNative, images.first(where: { $0.id == id })?.analysis != nil { continue }
      do {
        let analysis = try await Task.detached(priority: .userInitiated) {
          try ImageAnalyzer.analyze(originalURL: originalURL, candidateURL: candidateURL)
        }.value
        if let index = images.firstIndex(where: { $0.id == id }) {
          images[index].analysis = analysis
        }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
    guard !work.isEmpty else {
      isBusy = false
      status = "Add at least one variant to compare"
      return
    }

    guard let analysisTier else {
      isBusy = false
      status = "Choose a local analysis pack. You can keep inspecting the images now."
      return
    }

    let engine = ResearchAnalysisEngine()
    runtimePreparationMessage = "Checking the \(analysisTier.title.lowercased()) pack…"
    runtimePreparationProgress = 0
    status = "Checking the local research engine…"
    do {
      _ = try await AnalysisRuntimeInstaller().install(tier: analysisTier) { [weak self] phase in
        await self?.showRuntimePhase(phase)
      }
    } catch {
      let message = Self.friendlyRuntimeFailure(error)
      runtimePreparationMessage = nil
      runtimePreparationFailure = message
      researchFailure = message
      status = "The local research engine needs attention"
      isBusy = false
      return
    }

    runtimePreparationMessage = "Loading the \(analysisTier.title.lowercased()) models…"
    runtimePreparationProgress = 0.4
    status = "Running the \(analysisTier.title) analysis locally…"
    do {
      let result = try await engine.analyze(
        originalURL: originalURL,
        candidates: work.map { id, url in
          ResearchAnalysisInput(id: id.uuidString, url: url)
        },
        tier: analysisTier
      ) { [weak self] progress in
        await self?.showAnalysisProgress(progress)
      }
      for candidate in result.candidates {
        guard
          let id = UUID(uuidString: candidate.id),
          let index = images.firstIndex(where: { $0.id == id })
        else { continue }
        images[index].researchAnalysis = candidate
      }
      researchEngineName = result.engine
      status =
        "Research pipeline complete · metadata from \(original.name) → \(keeper?.name ?? "no keeper picked")"
    } catch {
      let message = Self.friendlyRuntimeFailure(error)
      researchFailure = message
      runtimePreparationFailure = message
      status = "The local research engine needs attention"
    }
    runtimePreparationMessage = nil
    runtimePreparationProgress = 0
    isBusy = false
  }

  func retryAnalysis() async {
    await analyzeCandidates()
  }

  func selectAnalysisTier(_ tier: AnalysisTier) async {
    guard !isBusy else { return }
    analysisTier = tier
    preferences.save(tier)
    runtimePreparationFailure = nil
    guard !images.isEmpty else {
      status = "\(tier.title) analysis pack selected"
      return
    }
    await analyzeCandidates()
  }

  func chooseAnotherAnalysisTier() {
    analysisTier = nil
    preferences.save(nil)
    runtimePreparationFailure = nil
    runtimePreparationMessage = nil
    runtimePreparationProgress = 0
    isBusy = false
    status = "Choose a local analysis pack. You can keep inspecting the images now."
  }

  func removeAll() {
    images = []
    originalID = nil
    keeperID = nil
    view = .grid
    zoom = 1
    runtimePreparationMessage = nil
    runtimePreparationProgress = 0
    runtimePreparationFailure = nil
    researchFailure = nil
    status = "Drop the original and its variants"
  }

  func transferMetadata() {
    guard let original, let keeper else { return }
    let panel = NSSavePanel()
    panel.nameFieldStringValue = MetadataTransfer.outputFilename(for: keeper.name)
    panel.canCreateDirectories = true
    if let type = UTType(filenameExtension: keeper.url.pathExtension) {
      panel.allowedContentTypes = [type]
    }
    guard panel.runModal() == .OK, let destinationURL = panel.url else {
      status = "Cancelled - nothing was written"
      return
    }

    do {
      try MetadataTransfer.write(
        originalURL: original.url,
        keeperURL: keeper.url,
        destinationURL: destinationURL
      )
      status =
        "Wrote \(original.metadata.count) metadata fields → \(destinationURL.lastPathComponent)"
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func passes(_ image: LoadedImage) -> Bool {
    guard let analysis = image.researchAnalysis else { return false }
    return ResearchRanking.passes(analysis, thresholds: thresholds)
  }

  private static func friendlyRuntimeFailure(_ error: Error) -> String {
    if let installerError = error as? AnalysisRuntimeInstallerError {
      return installerError.localizedDescription
    }
    return
      "Grain could not finish preparing its private analysis models. Check your internet connection and try again. Your images have not left this Mac."
  }

  private func showRuntimePhase(_ phase: String) {
    runtimePreparationMessage = phase
    let nextProgress: Double
    if phase.contains("Python") {
      nextProgress = 0.08
    } else if phase.contains("model source") {
      nextProgress = 0.22
    } else if phase.contains("checkpoint") {
      nextProgress = 0.3
    } else if phase.contains("Checking") {
      nextProgress = 0.36
    } else if phase.contains("ready") {
      nextProgress = 0.4
    } else {
      nextProgress = runtimePreparationProgress
    }
    runtimePreparationProgress = max(runtimePreparationProgress, nextProgress)
  }

  private func showAnalysisProgress(_ progress: ResearchAnalysisProgress) {
    runtimePreparationMessage = progress.message
    runtimePreparationProgress = max(
      runtimePreparationProgress, 0.4 + 0.6 * min(1, max(0, progress.fraction)))
    status = progress.message
  }
}
