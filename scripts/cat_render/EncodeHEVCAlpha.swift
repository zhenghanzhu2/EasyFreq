// Build: xcrun swiftc -parse-as-library -O EncodeHEVCAlpha.swift -o encode-hevc-alpha
// Usage: encode-hevc-alpha /absolute/png-frame-directory /absolute/kitten_idle.mov 24
// Frames are naturally sorted. Supply every frame once; don't duplicate the loop's first frame at its end.
// Input: equal-size, even-dimension RGBA PNG frames. Output: silent HEVC-with-alpha MOV.
import Foundation
import AVFoundation
import CoreVideo
import CoreGraphics
import ImageIO
import VideoToolbox
import Darwin

struct EncodeError: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}

@main
struct EncodeHEVCAlpha {
    static func main() async {
        do { try await encode() }
        catch {
            FileHandle.standardError.write(Data("ERROR: \(error)\n".utf8))
            exit(1)
        }
    }

    static func readImage(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            throw EncodeError("Cannot decode \(url.path)")
        }
        return image
    }

    static func encode() async throws {
        let args = CommandLine.arguments
        guard args.count == 4, let fps = Int32(args[3]), (1...60).contains(fps) else {
            throw EncodeError("Usage: encode-hevc-alpha <PNG directory> <new output.mov> <integer fps 1...60>")
        }
        let directory = URL(fileURLWithPath: args[1], isDirectory: true)
        let output = URL(fileURLWithPath: args[2])
        guard output.pathExtension.lowercased() == "mov" else { throw EncodeError("Output must end in .mov") }
        guard !FileManager.default.fileExists(atPath: output.path) else { throw EncodeError("Refusing to overwrite \(output.path)") }
        let frames = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "png" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard frames.count > 1 else { throw EncodeError("At least two rendered PNG frames are required") }
        let first = try readImage(frames[0])
        let width = first.width, height = first.height
        guard width % 2 == 0, height % 2 == 0 else { throw EncodeError("HEVC frame width and height must be even") }
        guard [.first, .last, .premultipliedFirst, .premultipliedLast].contains(first.alphaInfo) else {
            throw EncodeError("First PNG has no alpha channel")
        }
        let writer = try AVAssetWriter(outputURL: output, fileType: .mov)
        let bitrate = max(1_000_000, min(16_000_000, Int(Double(width * height) * Double(fps) * 0.6)))
        let compression: [String: Any] = [
            AVVideoAverageBitRateKey: bitrate,
            AVVideoExpectedSourceFrameRateKey: fps,
            AVVideoMaxKeyFrameIntervalKey: fps,
            AVVideoAllowFrameReorderingKey: false,
            kVTCompressionPropertyKey_TargetQualityForAlpha as String: 0.95,
            kVTCompressionPropertyKey_AlphaChannelMode as String: kVTAlphaChannelMode_PremultipliedAlpha
        ]
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevcWithAlpha,
            AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: compression,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_IEC_sRGB,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        ]
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw EncodeError("This Mac cannot apply HEVC-with-alpha encoding settings")
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        guard writer.canAdd(input) else { throw EncodeError("Cannot add video input") }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? EncodeError("Cannot start writer") }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool, let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else {
            throw EncodeError("Cannot allocate pixel buffer pool or sRGB color space")
        }

        do {
            for (index, url) in frames.enumerated() {
                let waitStart = Date()
                while !input.isReadyForMoreMediaData {
                    if writer.status == .failed { throw writer.error ?? EncodeError("Writer failed") }
                    guard Date().timeIntervalSince(waitStart) < 30 else { throw EncodeError("Encoder stalled for 30 seconds") }
                    try await Task.sleep(nanoseconds: 2_000_000)
                }
                try autoreleasepool {
                    let image = try readImage(url)
                    guard image.width == width, image.height == height else { throw EncodeError("Mismatched dimensions: \(url.lastPathComponent)") }
                    var pixelBuffer: CVPixelBuffer?
                    guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess,
                          let pixelBuffer else { throw EncodeError("Cannot allocate frame buffer") }
                    CVPixelBufferLockBaseAddress(pixelBuffer, [])
                    defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
                    guard let context = CGContext(data: CVPixelBufferGetBaseAddress(pixelBuffer), width: width, height: height,
                                                  bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                                                  space: colorSpace,
                                                  bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue) else {
                        throw EncodeError("Cannot create frame CGContext")
                    }
                    context.setBlendMode(.copy)
                    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                    CVBufferSetAttachment(pixelBuffer, kCVImageBufferAlphaChannelModeKey, kCVImageBufferAlphaChannelMode_PremultipliedAlpha, .shouldPropagate)
                    CVBufferSetAttachment(pixelBuffer, kCVImageBufferCGColorSpaceKey, colorSpace, .shouldPropagate)
                    guard adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: Int64(index), timescale: fps)) else {
                        throw writer.error ?? EncodeError("Cannot append frame \(index)")
                    }
                }
                if index % Int(fps) == 0 { print("encoded \(index + 1)/\(frames.count)") }
            }
            writer.endSession(atSourceTime: CMTime(value: Int64(frames.count), timescale: fps))
            input.markAsFinished()
            await writer.finishWriting()
            guard writer.status == .completed else { throw writer.error ?? EncodeError("Writer did not complete") }
        } catch {
            writer.cancelWriting()
            throw error
        }

        let asset = AVURLAsset(url: output)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw EncodeError("No encoded video track") }
        let characteristics = try await track.load(.mediaCharacteristics)
        guard characteristics.contains(.containsAlphaChannel) else { throw EncodeError("Encoded movie is missing alpha metadata") }
        let duration = try await asset.load(.duration)
        let expectedSeconds = Double(frames.count) / Double(fps)
        guard abs(duration.seconds - expectedSeconds) < 0.001 else { throw EncodeError("Encoded movie has the wrong duration") }
        guard try await asset.loadTracks(withMediaType: .audio).isEmpty else { throw EncodeError("Cat animation must have no audio track") }
        // Decode the whole sequence: a valid first frame does not prove the
        // remaining loop was encoded or that timestamps stayed evenly spaced.
        let reader = try AVAssetReader(asset: asset)
        let readback = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        readback.alwaysCopiesSampleData = false
        guard reader.canAdd(readback) else { throw EncodeError("Cannot read encoded frames") }
        reader.add(readback)
        guard reader.startReading() else { throw reader.error ?? EncodeError("Cannot start readback") }
        var decodedFrames = 0
        while let sample = readback.copyNextSampleBuffer() {
            let seconds = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard abs(seconds - Double(decodedFrames) / Double(fps)) < 0.001,
                  let buffer = CMSampleBufferGetImageBuffer(sample),
                  CVPixelBufferGetWidth(buffer) == width, CVPixelBufferGetHeight(buffer) == height else {
                throw EncodeError("Readback frame size or timestamp mismatch at frame \(decodedFrames)")
            }
            decodedFrames += 1
        }
        guard reader.status == .completed, decodedFrames == frames.count else {
            throw reader.error ?? EncodeError("Decoded \(decodedFrames) frames, expected \(frames.count)")
        }
        let (decoded, _) = try await AVAssetImageGenerator(asset: asset).image(at: .zero)
        let inputRange = try alphaRange(first)
        let decodedRange = try alphaRange(decoded)
        guard inputRange.min >= 250 || decodedRange.min < 250 else { throw EncodeError("Alpha metadata exists, but decoded transparency was lost") }
        print("VERIFIED \(width)x\(height) frames=\(frames.count) fps=\(fps) seconds=\(Double(frames.count) / Double(fps)) alpha=\(decodedRange.min)...\(decodedRange.max) output=\(output.path)")
    }

    static func alphaRange(_ image: CGImage) throws -> (min: UInt8, max: UInt8) {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        return try bytes.withUnsafeMutableBytes { storage in
            guard let context = CGContext(data: storage.baseAddress, width: image.width, height: image.height,
                                          bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw EncodeError("Cannot inspect alpha") }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            var low: UInt8 = 255, high: UInt8 = 0
            let values = storage.bindMemory(to: UInt8.self)
            for index in stride(from: 3, to: values.count, by: 4) { low = min(low, values[index]); high = max(high, values[index]) }
            return (low, high)
        }
    }
}
