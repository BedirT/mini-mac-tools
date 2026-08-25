import CoreGraphics
import Foundation
import ImageIO

nonisolated struct PatchRegion: Sendable, Equatable {
  let x: Int
  let y: Int
  let width: Int
  let height: Int
}

nonisolated struct StructuralComparison: Sendable, Equatable {
  let meanDistance: Double
  let worstPatchDistance: Double
  let worstPatch: PatchRegion
}

nonisolated enum StructuralMetrics {
  static func compare(
    _ original: [Double],
    _ candidate: [Double],
    width: Int,
    height: Int,
    patchSize: Int = 40
  ) -> StructuralComparison {
    precondition(original.count == candidate.count)
    precondition(original.count == width * height)

    var patches: [(distance: Double, region: PatchRegion)] = []
    let effectivePatch = max(8, min(patchSize, width, height))

    for y in stride(from: 0, to: height, by: effectivePatch) {
      for x in stride(from: 0, to: width, by: effectivePatch) {
        let patchWidth = min(effectivePatch, width - x)
        let patchHeight = min(effectivePatch, height - y)
        guard patchWidth >= 8, patchHeight >= 8 else { continue }
        let similarity = ssim(
          original,
          candidate,
          imageWidth: width,
          x: x,
          y: y,
          width: patchWidth,
          height: patchHeight
        )
        patches.append(
          (1 - similarity, PatchRegion(x: x, y: y, width: patchWidth, height: patchHeight)))
      }
    }

    guard !patches.isEmpty else {
      return StructuralComparison(
        meanDistance: 0,
        worstPatchDistance: 0,
        worstPatch: PatchRegion(x: 0, y: 0, width: width, height: height)
      )
    }

    let mean = patches.reduce(0) { $0 + $1.distance } / Double(patches.count)
    let sorted = patches.sorted { $0.distance < $1.distance }
    let percentileIndex = min(sorted.count - 1, max(0, Int(ceil(Double(sorted.count) * 0.95)) - 1))
    let percentile = sorted[percentileIndex]

    return StructuralComparison(
      meanDistance: clamped(mean),
      worstPatchDistance: clamped(percentile.distance),
      worstPatch: percentile.region
    )
  }

  private static func ssim(
    _ a: [Double],
    _ b: [Double],
    imageWidth: Int,
    x: Int,
    y: Int,
    width: Int,
    height: Int
  ) -> Double {
    let count = Double(width * height)
    var meanA = 0.0
    var meanB = 0.0

    for row in y..<(y + height) {
      for column in x..<(x + width) {
        let index = row * imageWidth + column
        meanA += a[index]
        meanB += b[index]
      }
    }
    meanA /= count
    meanB /= count

    var varianceA = 0.0
    var varianceB = 0.0
    var covariance = 0.0
    for row in y..<(y + height) {
      for column in x..<(x + width) {
        let index = row * imageWidth + column
        let deltaA = a[index] - meanA
        let deltaB = b[index] - meanB
        varianceA += deltaA * deltaA
        varianceB += deltaB * deltaB
        covariance += deltaA * deltaB
      }
    }

    let denominator = max(1, count - 1)
    varianceA /= denominator
    varianceB /= denominator
    covariance /= denominator

    let c1 = 6.5025
    let c2 = 58.5225
    let luminance = (2 * meanA * meanB + c1) / (meanA * meanA + meanB * meanB + c1)
    let structure = (2 * covariance + c2) / (varianceA + varianceB + c2)
    return clamped(luminance * structure)
  }

  private static func clamped(_ value: Double) -> Double {
    min(1, max(0, value))
  }
}

nonisolated struct CandidateScore<ID: Hashable & Sendable>: Sendable {
  let id: ID
  let meanDistance: Double
  let worstPatchDistance: Double
  let detailScore: Double
}

nonisolated struct FidelityThresholds: Sendable {
  var meanDistance = 0.20
  var worstPatchDistance = 0.34
}

nonisolated enum FidelityRanking {
  static func passes<ID>(_ score: CandidateScore<ID>, thresholds: FidelityThresholds) -> Bool {
    score.meanDistance <= thresholds.meanDistance
      && score.worstPatchDistance <= thresholds.worstPatchDistance
  }

  static func ranked<ID>(_ scores: [CandidateScore<ID>], thresholds: FidelityThresholds)
    -> [CandidateScore<ID>]
  {
    scores
      .filter { passes($0, thresholds: thresholds) }
      .sorted {
        if $0.detailScore == $1.detailScore {
          return $0.worstPatchDistance < $1.worstPatchDistance
        }
        return $0.detailScore > $1.detailScore
      }
  }
}

nonisolated struct ImageAnalysis: Sendable {
  let meanDistance: Double
  let worstPatchDistance: Double
  let visualChange: Double
  let detailScore: Double
  let worstPatch: PatchRegion
  let analysisWidth: Int
  let analysisHeight: Int
  let aspectRatioMatches: Bool
}

nonisolated enum ImageAnalyzer {
  private struct Raster {
    let luminance: [Double]
    let width: Int
    let height: Int
  }

  static func analyze(originalURL: URL, candidateURL: URL) throws -> ImageAnalysis {
    let originalDimensions = try dimensions(at: originalURL)
    let candidateDimensions = try dimensions(at: candidateURL)
    let width = min(480, originalDimensions.width)
    let height = max(
      8,
      Int(
        (Double(width) * Double(originalDimensions.height) / Double(originalDimensions.width))
          .rounded()))
    let original = try raster(at: originalURL, width: width, height: height)
    let candidate = try raster(at: candidateURL, width: width, height: height)
    let comparison = StructuralMetrics.compare(
      original.luminance,
      candidate.luminance,
      width: width,
      height: height
    )
    let detail = detailScore(candidate.luminance, width: width, height: height)
    let aspectDelta = abs(
      Double(originalDimensions.width) / Double(originalDimensions.height)
        - Double(candidateDimensions.width) / Double(candidateDimensions.height)
    )

    return ImageAnalysis(
      meanDistance: comparison.meanDistance,
      worstPatchDistance: comparison.worstPatchDistance,
      visualChange: 1 - globalSSIM(original.luminance, candidate.luminance),
      detailScore: detail,
      worstPatch: comparison.worstPatch,
      analysisWidth: width,
      analysisHeight: height,
      aspectRatioMatches: aspectDelta < 0.01
    )
  }

  static func dimensions(at url: URL) throws -> (width: Int, height: Int) {
    guard
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int
    else {
      throw GrainError.unreadableImage(url.lastPathComponent)
    }
    return (width, height)
  }

  private static func raster(at url: URL, width: Int, height: Int) throws -> Raster {
    guard
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source,
        0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: max(width, height),
        ] as CFDictionary
      )
    else {
      throw GrainError.unreadableImage(url.lastPathComponent)
    }

    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let drewImage = bytes.withUnsafeMutableBytes { buffer -> Bool in
      guard
        let context = CGContext(
          data: buffer.baseAddress,
          width: width,
          height: height,
          bitsPerComponent: 8,
          bytesPerRow: width * 4,
          space: colorSpace,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
      else { return false }
      context.interpolationQuality = .high
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drewImage else { throw GrainError.unreadableImage(url.lastPathComponent) }

    var luminance = [Double](repeating: 0, count: width * height)
    for index in luminance.indices {
      let byteIndex = index * 4
      luminance[index] =
        0.299 * Double(bytes[byteIndex])
        + 0.587 * Double(bytes[byteIndex + 1])
        + 0.114 * Double(bytes[byteIndex + 2])
    }
    return Raster(luminance: luminance, width: width, height: height)
  }

  private static func globalSSIM(_ a: [Double], _ b: [Double]) -> Double {
    guard a.count == b.count, !a.isEmpty else { return 0 }
    let count = Double(a.count)
    let meanA = a.reduce(0, +) / count
    let meanB = b.reduce(0, +) / count
    var varianceA = 0.0
    var varianceB = 0.0
    var covariance = 0.0
    for index in a.indices {
      let deltaA = a[index] - meanA
      let deltaB = b[index] - meanB
      varianceA += deltaA * deltaA
      varianceB += deltaB * deltaB
      covariance += deltaA * deltaB
    }
    let denominator = max(1, count - 1)
    varianceA /= denominator
    varianceB /= denominator
    covariance /= denominator
    let c1 = 6.5025
    let c2 = 58.5225
    let score =
      ((2 * meanA * meanB + c1) * (2 * covariance + c2))
      / ((meanA * meanA + meanB * meanB + c1) * (varianceA + varianceB + c2))
    return min(1, max(0, score))
  }

  private static func detailScore(_ pixels: [Double], width: Int, height: Int) -> Double {
    guard width > 2, height > 2 else { return 0 }
    var values: [Double] = []
    values.reserveCapacity((width - 2) * (height - 2))
    for y in 1..<(height - 1) {
      for x in 1..<(width - 1) {
        let index = y * width + x
        values.append(
          4 * pixels[index] - pixels[index - 1] - pixels[index + 1]
            - pixels[index - width] - pixels[index + width]
        )
      }
    }
    let mean = values.reduce(0, +) / Double(values.count)
    let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
    return min(100, log1p(variance) * 9)
  }
}

nonisolated enum GrainError: LocalizedError {
  case unreadableImage(String)
  case noImageSource
  case cannotCreateOutput
  case cannotWriteOutput

  var errorDescription: String? {
    switch self {
    case .unreadableImage(let name): "Grain could not read \(name)."
    case .noImageSource: "The selected image has no readable image source."
    case .cannotCreateOutput: "Grain could not create the output file."
    case .cannotWriteOutput: "ImageIO could not finish writing the output file."
    }
  }
}
