import Foundation

nonisolated struct AnalysisRuntimeInstallerConfiguration: Sendable {
  let scriptURL: URL?
  let environment: [String: String]

  init(
    scriptURL: URL? = nil,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) {
    self.scriptURL = scriptURL
    self.environment = environment
  }
}

nonisolated enum AnalysisRuntimeInstallerError: LocalizedError, Sendable {
  case installerNotFound
  case launchFailed(String)
  case installFailed(String)

  var errorDescription: String? {
    switch self {
    case .installerNotFound:
      "Grain’s built-in model installer is missing. Re-download the app and try again."
    case .launchFailed(let detail):
      "Grain could not start its model installer: \(detail)"
    case .installFailed(let detail):
      "The local model installation did not finish. \(detail)"
    }
  }
}

nonisolated struct AnalysisRuntimeInstaller: Sendable {
  let configuration: AnalysisRuntimeInstallerConfiguration

  init(configuration: AnalysisRuntimeInstallerConfiguration = .init()) {
    self.configuration = configuration
  }

  func install(
    tier: AnalysisTier = .full,
    progress: @escaping @Sendable (String) async -> Void = { _ in }
  ) async throws -> String {
    let configuration = configuration
    return try await Task.detached(priority: .userInitiated) {
      let script = try Self.resolveScript(configuration)
      let process = Process()
      let pipe = Pipe()
      process.executableURL = URL(fileURLWithPath: "/bin/bash")
      process.arguments = [script.path]
      process.currentDirectoryURL = script.deletingLastPathComponent()
      process.standardOutput = pipe
      process.standardError = pipe

      var environment = configuration.environment
      let analysisDirectory = script.deletingLastPathComponent()
      environment["GRAIN_ANALYSIS_DIR"] = analysisDirectory.path
      environment["GRAIN_ANALYSIS_TIER"] = tier.rawValue
      let bundledUV = analysisDirectory.appendingPathComponent("uv")
      if FileManager.default.isExecutableFile(atPath: bundledUV.path) {
        environment["GRAIN_UV"] = bundledUV.path
      }
      process.environment = environment

      do {
        try process.run()
      } catch {
        throw AnalysisRuntimeInstallerError.launchFailed(error.localizedDescription)
      }
      var output = Data()
      var deliveredPhaseCount = 0
      while true {
        let chunk = pipe.fileHandleForReading.availableData
        if chunk.isEmpty { break }
        output.append(chunk)
        let rendered = String(decoding: output, as: UTF8.self)
        let phases = Self.phases(in: rendered)
        for phase in phases.dropFirst(deliveredPhaseCount) {
          await progress(phase)
        }
        deliveredPhaseCount = phases.count
      }
      process.waitUntilExit()
      let rendered = String(decoding: output, as: UTF8.self)
      guard process.terminationReason == .exit, process.terminationStatus == 0 else {
        let usefulLines = rendered.split(whereSeparator: \.isNewline).suffix(6).joined(
          separator: " ")
        throw AnalysisRuntimeInstallerError.installFailed(String(usefulLines.prefix(800)))
      }
      return rendered
    }.value
  }

  private static func phases(in output: String) -> [String] {
    output.split(whereSeparator: \.isNewline).compactMap { line in
      let prefix = "GRAIN_PHASE\t"
      guard line.hasPrefix(prefix) else { return nil }
      return String(line.dropFirst(prefix.count))
    }
  }

  private static func resolveScript(
    _ configuration: AnalysisRuntimeInstallerConfiguration
  ) throws -> URL {
    var candidates: [URL] = []
    if let scriptURL = configuration.scriptURL { candidates.append(scriptURL) }
    if let resourceURL = Bundle.main.resourceURL {
      candidates.append(resourceURL.appendingPathComponent("Analysis/bootstrap_runtime.sh"))
    }
    candidates.append(
      URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Analysis/bootstrap_runtime.sh")
    )
    guard
      let script = candidates.first(where: {
        FileManager.default.fileExists(atPath: $0.path)
      })
    else {
      throw AnalysisRuntimeInstallerError.installerNotFound
    }
    return script
  }
}
