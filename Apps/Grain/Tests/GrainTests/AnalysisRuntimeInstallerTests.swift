import Foundation
import Testing

@testable import Grain

@Test func runtimeInstallerRunsBundledBootstrapWithItsAnalysisDirectory() async throws {
  let directory = try temporaryDirectory()
  defer { try? FileManager.default.removeItem(at: directory) }
  let script = directory.appendingPathComponent("bootstrap_runtime.sh")
  try Data(
    "#!/bin/bash\nprintf 'GRAIN_PHASE\\tInstalling packages…\\n'\nprintf 'analysis=%s tier=%s\\n' \"$GRAIN_ANALYSIS_DIR\" \"$GRAIN_ANALYSIS_TIER\"\n"
      .utf8
  ).write(to: script)
  let recorder = PhaseRecorder()

  let output = try await AnalysisRuntimeInstaller(
    configuration: .init(scriptURL: script, environment: ["PATH": "/bin:/usr/bin"])
  ).install(tier: .essential) { phase in
    await recorder.append(phase)
  }

  #expect(output.contains("analysis=\(directory.path)"))
  #expect(output.contains("tier=essential"))
  #expect(await recorder.values == ["Installing packages…"])
}

private actor PhaseRecorder {
  var values: [String] = []

  func append(_ phase: String) {
    values.append(phase)
  }
}

@Test func runtimeInstallerPresentsAFriendlyFailureInsteadOfPythonImports() async throws {
  let directory = try temporaryDirectory()
  defer { try? FileManager.default.removeItem(at: directory) }
  let script = directory.appendingPathComponent("bootstrap_runtime.sh")
  try Data("#!/bin/bash\nprintf 'download interrupted\\n' >&2\nexit 2\n".utf8).write(
    to: script)

  do {
    _ = try await AnalysisRuntimeInstaller(
      configuration: .init(scriptURL: script, environment: ["PATH": "/bin:/usr/bin"])
    ).install()
    Issue.record("Expected installation to fail")
  } catch {
    #expect(error.localizedDescription.contains("local model installation did not finish"))
    #expect(error.localizedDescription.contains("download interrupted"))
  }
}

private func temporaryDirectory() throws -> URL {
  let url = FileManager.default.temporaryDirectory
    .appendingPathComponent("grain-installer-test-\(UUID().uuidString)", isDirectory: true)
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}
