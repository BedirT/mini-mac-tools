import Foundation
import ImageIO

nonisolated struct MetadataField: Sendable, Identifiable {
  let label: String
  let value: String

  var id: String { label }
}

nonisolated struct MetadataSummary: Sendable {
  let count: Int
  let fields: [MetadataField]

  static let empty = MetadataSummary(count: 0, fields: [])
}

nonisolated enum MetadataTransfer {
  private static var transferableDictionaries: [CFString] {
    [
      kCGImagePropertyExifDictionary,
      kCGImagePropertyGPSDictionary,
      kCGImagePropertyIPTCDictionary,
      kCGImagePropertyTIFFDictionary,
    ]
  }

  private static var protectedProperties: [CFString: Set<CFString>] {
    var tiff: Set<CFString> = [
      kCGImagePropertyTIFFCompression,
      kCGImagePropertyTIFFPhotometricInterpretation,
      kCGImagePropertyTIFFOrientation,
      kCGImagePropertyTIFFXResolution,
      kCGImagePropertyTIFFYResolution,
      kCGImagePropertyTIFFResolutionUnit,
      kCGImagePropertyTIFFTransferFunction,
      kCGImagePropertyTIFFWhitePoint,
      kCGImagePropertyTIFFPrimaryChromaticities,
      kCGImagePropertyTIFFTileWidth,
      kCGImagePropertyTIFFTileLength,
    ]
    if #available(macOS 14.4, *) {
      tiff.insert(kCGImagePropertyTIFFXPosition)
      tiff.insert(kCGImagePropertyTIFFYPosition)
    }
    return [
      kCGImagePropertyTIFFDictionary: tiff,
      kCGImagePropertyExifDictionary: [
        kCGImagePropertyExifPixelXDimension,
        kCGImagePropertyExifPixelYDimension,
        kCGImagePropertyExifColorSpace,
        kCGImagePropertyExifGamma,
      ],
      kCGImagePropertyIPTCDictionary: [
        kCGImagePropertyIPTCImageOrientation
      ],
    ]
  }

  private static var protectedMetadataPaths: [String] {
    [
      "tiff:Compression",
      "tiff:PhotometricInterpretation",
      "tiff:Orientation",
      "tiff:XResolution",
      "tiff:YResolution",
      "tiff:XPosition",
      "tiff:YPosition",
      "tiff:ResolutionUnit",
      "tiff:TransferFunction",
      "tiff:WhitePoint",
      "tiff:PrimaryChromaticities",
      "tiff:TileWidth",
      "tiff:TileLength",
      "exif:PixelXDimension",
      "exif:PixelYDimension",
      "exif:ColorSpace",
      "exif:Gamma",
      "iptc:ImageOrientation",
      "photoshop:Orientation",
    ]
  }

  static func summary(at url: URL) -> MetadataSummary {
    guard
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    else { return .empty }

    var fields: [MetadataField] = []
    let tiff = dictionary(properties[kCGImagePropertyTIFFDictionary])
    let exif = dictionary(properties[kCGImagePropertyExifDictionary])
    let gps = dictionary(properties[kCGImagePropertyGPSDictionary])
    let iptc = dictionary(properties[kCGImagePropertyIPTCDictionary])

    append("Make", tiff[kCGImagePropertyTIFFMake], to: &fields)
    append("Model", tiff[kCGImagePropertyTIFFModel], to: &fields)
    append("Date taken", exif[kCGImagePropertyExifDateTimeOriginal], to: &fields)
    append("Date digitized", exif[kCGImagePropertyExifDateTimeDigitized], to: &fields)
    append("Description", tiff[kCGImagePropertyTIFFImageDescription], to: &fields)
    append("Artist", tiff[kCGImagePropertyTIFFArtist], to: &fields)
    append("Copyright", tiff[kCGImagePropertyTIFFCopyright], to: &fields)
    append("Software", tiff[kCGImagePropertyTIFFSoftware], to: &fields)
    append("Lens", exif[kCGImagePropertyExifLensModel], to: &fields)
    append("Exposure", exif[kCGImagePropertyExifExposureTime], to: &fields)
    append("F number", exif[kCGImagePropertyExifFNumber], to: &fields)
    append("ISO", exif[kCGImagePropertyExifISOSpeedRatings], to: &fields)
    append("Focal length", exif[kCGImagePropertyExifFocalLength], to: &fields)
    appendCoordinate(
      "Latitude", value: gps[kCGImagePropertyGPSLatitude],
      reference: gps[kCGImagePropertyGPSLatitudeRef], to: &fields)
    appendCoordinate(
      "Longitude", value: gps[kCGImagePropertyGPSLongitude],
      reference: gps[kCGImagePropertyGPSLongitudeRef], to: &fields)
    append("Caption", iptc[kCGImagePropertyIPTCCaptionAbstract], to: &fields)
    append("Keywords", iptc[kCGImagePropertyIPTCKeywords], to: &fields)

    let dictionaryCount = transferableDictionaries.reduce(0) { partial, key in
      partial + dictionary(properties[key]).count
    }
    let tagCount: Int
    if let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) {
      tagCount = (CGImageMetadataCopyTags(metadata) as? [Any])?.count ?? 0
    } else {
      tagCount = 0
    }
    let metadataCount = max(dictionaryCount, tagCount)
    return MetadataSummary(count: metadataCount, fields: fields)
  }

  static func mergedProperties(
    original: [CFString: Any],
    keeper: [CFString: Any]
  ) -> [CFString: Any] {
    var result = keeper
    for key in transferableDictionaries {
      let sourceDictionary = dictionary(original[key])
      guard !sourceDictionary.isEmpty else { continue }

      var mergedDictionary = dictionary(keeper[key])
      for (property, value) in sourceDictionary where !isProtected(property, in: key) {
        mergedDictionary[property] = value
      }
      if !mergedDictionary.isEmpty {
        result[key] = mergedDictionary
      }
    }
    return result
  }

  static func write(originalURL: URL, keeperURL: URL, destinationURL: URL) throws {
    guard
      let originalSource = CGImageSourceCreateWithURL(originalURL as CFURL, nil),
      let keeperSource = CGImageSourceCreateWithURL(keeperURL as CFURL, nil),
      let originalProperties = CGImageSourceCopyPropertiesAtIndex(originalSource, 0, nil)
        as? [CFString: Any],
      let keeperProperties = CGImageSourceCopyPropertiesAtIndex(keeperSource, 0, nil),
      let type = CGImageSourceGetType(keeperSource)
    else { throw GrainError.noImageSource }

    if let originalMetadata = copiedTransferableMetadata(from: originalSource) {
      guard let destination = CGImageDestinationCreateWithURL(destinationURL as CFURL, type, 1, nil)
      else {
        throw GrainError.cannotCreateOutput
      }

      let options: [CFString: Any] = [
        kCGImageDestinationMetadata: originalMetadata,
        kCGImageDestinationMergeMetadata: true,
      ]
      var error: Unmanaged<CFError>?
      if CGImageDestinationCopyImageSource(
        destination, keeperSource, options as CFDictionary, &error)
      {
        return
      }
    }

    guard let destination = CGImageDestinationCreateWithURL(destinationURL as CFURL, type, 1, nil)
    else {
      throw GrainError.cannotCreateOutput
    }

    let merged = mergedProperties(
      original: originalProperties,
      keeper: keeperProperties as? [CFString: Any] ?? [:]
    )
    CGImageDestinationAddImageFromSource(destination, keeperSource, 0, merged as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw GrainError.cannotWriteOutput }
  }

  static func outputFilename(for filename: String) -> String {
    let url = URL(fileURLWithPath: filename)
    let stem = url.deletingPathExtension().lastPathComponent
    let fileExtension = url.pathExtension
    return fileExtension.isEmpty
      ? "\(stem)-with-metadata"
      : "\(stem)-with-metadata.\(fileExtension)"
  }

  private static func dictionary(_ value: Any?) -> [CFString: Any] {
    value as? [CFString: Any] ?? [:]
  }

  private static func isProtected(_ property: CFString, in dictionary: CFString) -> Bool {
    protectedProperties[dictionary]?.contains(property) == true
  }

  private static func copiedTransferableMetadata(from source: CGImageSource) -> CGImageMetadata? {
    guard
      let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
      let mutableMetadata = CGImageMetadataCreateMutableCopy(metadata)
    else { return nil }

    for path in protectedMetadataPaths {
      _ = CGImageMetadataRemoveTagWithPath(mutableMetadata, nil, path as NSString)
    }
    return mutableMetadata
  }

  private static func append(_ label: String, _ value: Any?, to fields: inout [MetadataField]) {
    guard let value else { return }
    let rendered: String
    if let array = value as? [Any] {
      rendered = array.map { String(describing: $0) }.joined(separator: ", ")
    } else {
      rendered = String(describing: value)
    }
    guard !rendered.isEmpty else { return }
    fields.append(MetadataField(label: label, value: rendered))
  }

  private static func appendCoordinate(
    _ label: String,
    value: Any?,
    reference: Any?,
    to fields: inout [MetadataField]
  ) {
    guard let value else { return }
    let suffix = reference.map { " \($0)" } ?? ""
    fields.append(MetadataField(label: label, value: "\(value)\(suffix)"))
  }
}
