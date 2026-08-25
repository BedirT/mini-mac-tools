import CoreGraphics
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import Grain

@Test func sourceMetadataDoesNotReplaceKeeperGeometry() {
  let source: [CFString: Any] = [
    kCGImagePropertyPixelWidth: 400,
    kCGImagePropertyPixelHeight: 300,
    kCGImagePropertyOrientation: 6,
    kCGImagePropertyTIFFDictionary: [
      kCGImagePropertyTIFFMake: "Canon",
      kCGImagePropertyTIFFOrientation: 6,
    ],
    kCGImagePropertyExifDictionary: [
      kCGImagePropertyExifPixelXDimension: 400,
      kCGImagePropertyExifPixelYDimension: 300,
      kCGImagePropertyExifDateTimeOriginal: "1998:08:14 16:22:07",
    ],
  ]
  let keeper: [CFString: Any] = [
    kCGImagePropertyPixelWidth: 1600,
    kCGImagePropertyPixelHeight: 1200,
    kCGImagePropertyOrientation: 1,
  ]

  let merged = MetadataTransfer.mergedProperties(original: source, keeper: keeper)
  let tiff = merged[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
  let exif = merged[kCGImagePropertyExifDictionary] as? [CFString: Any]

  #expect(merged[kCGImagePropertyPixelWidth] as? Int == 1600)
  #expect(merged[kCGImagePropertyPixelHeight] as? Int == 1200)
  #expect(merged[kCGImagePropertyOrientation] as? Int == 1)
  #expect(tiff?[kCGImagePropertyTIFFMake] as? String == "Canon")
  #expect(tiff?[kCGImagePropertyTIFFOrientation] == nil)
  #expect(exif?[kCGImagePropertyExifPixelXDimension] == nil)
  #expect(exif?[kCGImagePropertyExifDateTimeOriginal] as? String == "1998:08:14 16:22:07")
}

@Test func mergedPropertiesKeepsKeeperTechnicalMetadata() {
  let source: [CFString: Any] = [
    kCGImagePropertyPixelWidth: 400,
    kCGImagePropertyPixelHeight: 300,
    kCGImagePropertyOrientation: 6,
    kCGImagePropertyProfileName: "Source profile",
    kCGImagePropertyTIFFDictionary: [
      kCGImagePropertyTIFFMake: "Canon",
      kCGImagePropertyTIFFCompression: 5,
      kCGImagePropertyTIFFXResolution: 72,
      kCGImagePropertyTIFFImageDescription: "Original description",
    ],
    kCGImagePropertyExifDictionary: [
      kCGImagePropertyExifColorSpace: 1,
      kCGImagePropertyExifDateTimeOriginal: "1998:08:14 16:22:07",
    ],
    kCGImagePropertyGPSDictionary: [
      kCGImagePropertyGPSLatitude: 49.28,
      kCGImagePropertyGPSLatitudeRef: "N",
    ],
    kCGImagePropertyIPTCDictionary: [
      kCGImagePropertyIPTCCaptionAbstract: "Original caption",
      kCGImagePropertyIPTCImageOrientation: 6,
    ],
    kCGImagePropertyJFIFDictionary: [
      kCGImagePropertyJFIFXDensity: 72
    ],
  ]
  let keeper: [CFString: Any] = [
    kCGImagePropertyPixelWidth: 1600,
    kCGImagePropertyPixelHeight: 1200,
    kCGImagePropertyOrientation: 1,
    kCGImagePropertyProfileName: "Keeper profile",
    kCGImagePropertyTIFFDictionary: [
      kCGImagePropertyTIFFCompression: 1,
      kCGImagePropertyTIFFXResolution: 300,
    ],
  ]

  let merged = MetadataTransfer.mergedProperties(original: source, keeper: keeper)
  let tiff = merged[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
  let exif = merged[kCGImagePropertyExifDictionary] as? [CFString: Any]
  let gps = merged[kCGImagePropertyGPSDictionary] as? [CFString: Any]
  let iptc = merged[kCGImagePropertyIPTCDictionary] as? [CFString: Any]

  #expect(merged[kCGImagePropertyPixelWidth] as? Int == 1600)
  #expect(merged[kCGImagePropertyPixelHeight] as? Int == 1200)
  #expect(merged[kCGImagePropertyOrientation] as? Int == 1)
  #expect(merged[kCGImagePropertyProfileName] as? String == "Keeper profile")
  #expect(tiff?[kCGImagePropertyTIFFMake] as? String == "Canon")
  #expect(tiff?[kCGImagePropertyTIFFImageDescription] as? String == "Original description")
  #expect(tiff?[kCGImagePropertyTIFFCompression] as? Int == 1)
  #expect(tiff?[kCGImagePropertyTIFFXResolution] as? Int == 300)
  #expect(exif?[kCGImagePropertyExifColorSpace] == nil)
  #expect(exif?[kCGImagePropertyExifDateTimeOriginal] as? String == "1998:08:14 16:22:07")
  #expect(gps?[kCGImagePropertyGPSLatitude] as? Double == 49.28)
  #expect(iptc?[kCGImagePropertyIPTCCaptionAbstract] as? String == "Original caption")
  #expect(iptc?[kCGImagePropertyIPTCImageOrientation] == nil)
  #expect(merged[kCGImagePropertyJFIFDictionary] == nil)
}

@Test func writeTransfersMetadataAndPreservesKeeperImageCharacteristics() throws {
  let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("GrainMetadata-\(UUID().uuidString)", isDirectory: true)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }

  let originalURL = directory.appendingPathComponent("original.jpg")
  let keeperURL = directory.appendingPathComponent("keeper.jpg")
  let outputURL = directory.appendingPathComponent("output.jpg")

  let originalMetadata = makeMetadata(
    make: "Original Camera",
    date: "1998:08:14 16:22:07",
    latitude: 49.2827,
    caption: "Original caption",
    xmpValue: "Original XMP value"
  )
  let keeperMetadata = makeMetadata(
    make: "Keeper Camera",
    date: "2026:01:02 03:04:05",
    latitude: 1,
    caption: "Keeper caption",
    xmpValue: "Keeper XMP value"
  )
  try writeImage(
    at: originalURL,
    width: 12,
    height: 8,
    orientation: 6,
    colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
    metadata: originalMetadata
  )
  try writeImage(
    at: keeperURL,
    width: 20,
    height: 13,
    orientation: 3,
    colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!,
    metadata: keeperMetadata
  )

  let keeperSource = try #require(CGImageSourceCreateWithURL(keeperURL as CFURL, nil))
  let keeperProperties = try #require(
    CGImageSourceCopyPropertiesAtIndex(keeperSource, 0, nil) as? [CFString: Any])
  let keeperType = try #require(CGImageSourceGetType(keeperSource))
  try MetadataTransfer.write(
    originalURL: originalURL, keeperURL: keeperURL, destinationURL: outputURL)

  let outputSource = try #require(CGImageSourceCreateWithURL(outputURL as CFURL, nil))
  let outputProperties = try #require(
    CGImageSourceCopyPropertiesAtIndex(outputSource, 0, nil) as? [CFString: Any])
  let outputType = try #require(CGImageSourceGetType(outputSource))
  let outputMetadata = try #require(CGImageSourceCopyMetadataAtIndex(outputSource, 0, nil))

  #expect(outputType == keeperType)
  #expect(
    outputProperties[kCGImagePropertyPixelWidth] as? Int == keeperProperties[
      kCGImagePropertyPixelWidth] as? Int)
  #expect(
    outputProperties[kCGImagePropertyPixelHeight] as? Int == keeperProperties[
      kCGImagePropertyPixelHeight] as? Int)
  #expect(
    outputProperties[kCGImagePropertyOrientation] as? Int == keeperProperties[
      kCGImagePropertyOrientation] as? Int)
  #expect(
    outputProperties[kCGImagePropertyProfileName] as? String == keeperProperties[
      kCGImagePropertyProfileName] as? String)

  let tiff = try #require(outputProperties[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
  let exif = try #require(outputProperties[kCGImagePropertyExifDictionary] as? [CFString: Any])
  let gps = try #require(outputProperties[kCGImagePropertyGPSDictionary] as? [CFString: Any])
  let iptc = try #require(outputProperties[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
  let keeperTIFF = try #require(
    keeperProperties[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
  let keeperExif = try #require(
    keeperProperties[kCGImagePropertyExifDictionary] as? [CFString: Any])
  let keeperIPTC = try #require(
    keeperProperties[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
  #expect(tiff[kCGImagePropertyTIFFMake] as? String == "Original Camera")
  #expect(
    tiff[kCGImagePropertyTIFFOrientation] as? Int == keeperTIFF[kCGImagePropertyTIFFOrientation]
      as? Int)
  #expect(exif[kCGImagePropertyExifDateTimeOriginal] as? String == "1998:08:14 16:22:07")
  #expect(
    exif[kCGImagePropertyExifPixelXDimension] as? Int == keeperExif[
      kCGImagePropertyExifPixelXDimension] as? Int)
  #expect(
    exif[kCGImagePropertyExifPixelYDimension] as? Int == keeperExif[
      kCGImagePropertyExifPixelYDimension] as? Int)
  #expect(gps[kCGImagePropertyGPSLatitude] as? Double == 49.2827)
  #expect(iptc[kCGImagePropertyIPTCCaptionAbstract] as? String == "Original caption")
  #expect(
    iptc[kCGImagePropertyIPTCImageOrientation] as? Int == keeperIPTC[
      kCGImagePropertyIPTCImageOrientation] as? Int)
  #expect(
    CGImageMetadataCopyStringValueWithPath(outputMetadata, nil, "xmp:CreatorTool" as NSString)
      as? String == "Original XMP value")
}

private func makeMetadata(
  make: String,
  date: String,
  latitude: Double,
  caption: String,
  xmpValue: String
) -> CGMutableImageMetadata {
  let metadata = CGImageMetadataCreateMutable()
  _ = CGImageMetadataSetValueMatchingImageProperty(
    metadata,
    kCGImagePropertyTIFFDictionary,
    kCGImagePropertyTIFFMake,
    make as NSString
  )
  _ = CGImageMetadataSetValueMatchingImageProperty(
    metadata,
    kCGImagePropertyExifDictionary,
    kCGImagePropertyExifDateTimeOriginal,
    date as NSString
  )
  _ = CGImageMetadataSetValueMatchingImageProperty(
    metadata,
    kCGImagePropertyGPSDictionary,
    kCGImagePropertyGPSLatitude,
    latitude as NSNumber
  )
  _ = CGImageMetadataSetValueMatchingImageProperty(
    metadata,
    kCGImagePropertyIPTCDictionary,
    kCGImagePropertyIPTCCaptionAbstract,
    caption as NSString
  )
  _ = CGImageMetadataSetValueWithPath(
    metadata, nil, "xmp:CreatorTool" as NSString, xmpValue as NSString)
  return metadata
}

private func writeImage(
  at url: URL,
  width: Int,
  height: Int,
  orientation: Int,
  colorSpace: CGColorSpace,
  metadata: CGImageMetadata
) throws {
  let context = try #require(
    CGContext(
      data: nil,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: width * 4,
      space: colorSpace,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
  context.setFillColor(CGColor(red: 0.22, green: 0.48, blue: 0.72, alpha: 1))
  context.fill(CGRect(x: 0, y: 0, width: width, height: height))
  let image = try #require(context.makeImage())
  let type = UTType.jpeg.identifier as CFString
  let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type, 1, nil))
  let properties: [CFString: Any] = [
    kCGImagePropertyOrientation: orientation,
    kCGImagePropertyTIFFDictionary: [
      kCGImagePropertyTIFFOrientation: orientation
    ],
    kCGImagePropertyExifDictionary: [
      kCGImagePropertyExifPixelXDimension: width,
      kCGImagePropertyExifPixelYDimension: height,
    ],
  ]
  CGImageDestinationAddImageAndMetadata(
    destination,
    image,
    metadata,
    properties as CFDictionary
  )
  #expect(CGImageDestinationFinalize(destination))
}
