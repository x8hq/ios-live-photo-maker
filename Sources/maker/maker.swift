import AVFoundation
import CoreMedia
import ImageIO
import UniformTypeIdentifiers
import VideoToolbox

struct maker_error: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum maker_shape {
    case keep
    case screen
    case nine_sixteen
}

struct maker_result {
    let still: URL
    let movie: URL
    let seconds: Double
    let size: CGSize
}

enum live_maker {
    static let fps: Int32 = 30
    static let max_seconds = 3.0
    static let max_side: CGFloat = 1920
    static let screen_size = CGSize(width: 886, height: 1920)
    static let nine_sixteen_size = CGSize(width: 1080, height: 1920)
    static let min_cover_seconds = 0.5

    static func _00100_make(video: URL, start: Double, length: Double, shape: maker_shape,
                            report: @escaping @Sendable (String) -> Void) async throws -> maker_result {
        report("reading video")
        let asset = AVURLAsset(url: video)
        guard let source = try await asset.loadTracks(withMediaType: .video).first else {
            throw maker_error("this file has no video")
        }
        let (natural, preferred, whole) = try await source.load(.naturalSize, .preferredTransform, .timeRange)
        let available = whole.duration.seconds - start
        guard available > 0.6 else { throw maker_error("start is too close to the end of the video") }
        let seconds = min(length, max_seconds, available)
        let range = CMTimeRange(start: whole.start + CMTime(seconds: start, preferredTimescale: 600),
                                duration: CMTime(seconds: seconds, preferredTimescale: 600))

        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw maker_error("could not read the video track")
        }
        try track.insertTimeRange(range, of: source, at: .zero)

        let upright = CGRect(origin: .zero, size: natural).applying(preferred)
        let upright_size = CGSize(width: abs(upright.width), height: abs(upright.height))
        let render = _00101_render_size(upright_size, shape: shape)
        let transform = _00102_fit_transform(preferred: preferred, upright: upright, render: render, shape: shape)
        let video_composition = _00103_video_composition(track: track, transform: transform, render: render, duration: range.duration)

        let frames = Int((range.duration.seconds * Double(fps)).rounded(.down))
        guard frames > Int(fps) else { throw maker_error("the clip is too short") }
        let key_frame = max(Int(min_cover_seconds * Double(fps)), frames / 2)
        let id = UUID().uuidString.uppercased()

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "LIVE_" + String(id.prefix(8))
        let movie_url = folder.appendingPathComponent(name + ".MOV")
        let still_url = folder.appendingPathComponent(name + ".HEIC")

        let key_time = try await _00110_write_movie(composition: composition, track: track, video_composition: video_composition,
                                                     render: render, frames: frames, key_frame: key_frame, id: id, to: movie_url, report: report)
        report("rendering cover")
        try await _00120_write_still(composition: composition, video_composition: video_composition,
                                     at: CMTime(value: CMTimeValue(key_frame), timescale: fps), id: id, to: still_url)
        _ = key_time
        return maker_result(still: still_url, movie: movie_url, seconds: Double(frames) / Double(fps), size: render)
    }

    static func _00101_render_size(_ upright: CGSize, shape: maker_shape) -> CGSize {
        if shape != .keep {
            let size = shape == .screen ? screen_size : nine_sixteen_size
            return upright.width > upright.height ? CGSize(width: size.height, height: size.width) : size
        }
        let scale = max_side / max(upright.width, upright.height)
        return CGSize(width: _00104_even(upright.width * scale), height: _00104_even(upright.height * scale))
    }

    static func _00102_fit_transform(preferred: CGAffineTransform, upright: CGRect, render: CGSize, shape: maker_shape) -> CGAffineTransform {
        let width = abs(upright.width)
        let height = abs(upright.height)
        let to_origin = preferred.concatenating(CGAffineTransform(translationX: -upright.minX, y: -upright.minY))
        if shape != .keep {
            let scale = max(render.width / width, render.height / height)
            let dx = (render.width - width * scale) / 2
            let dy = (render.height - height * scale) / 2
            return to_origin
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: dx, y: dy))
        }
        return to_origin.concatenating(CGAffineTransform(scaleX: render.width / width, y: render.height / height))
    }

    static func _00103_video_composition(track: AVCompositionTrack, transform: CGAffineTransform, render: CGSize, duration: CMTime) -> AVMutableVideoComposition {
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
        layer.setTransform(transform, at: .zero)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
        instruction.layerInstructions = [layer]
        let composition = AVMutableVideoComposition()
        composition.renderSize = render
        composition.frameDuration = CMTime(value: 1, timescale: fps)
        composition.instructions = [instruction]
        composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        composition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        return composition
    }

    static func _00104_even(_ value: CGFloat) -> CGFloat {
        max(2, (value / 2).rounded(.down) * 2)
    }

    static func _00110_write_movie(composition: AVComposition, track: AVCompositionTrack, video_composition: AVVideoComposition,
                                   render: CGSize, frames: Int, key_frame: Int, id: String, to url: URL,
                                   report: @escaping @Sendable (String) -> Void) async throws -> CMTime {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.metadata = [_00111_content_identifier(id)]

        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: Int(render.width),
            AVVideoHeightKey: Int(render.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main_AutoLevel as String,
                AVVideoExpectedSourceFrameRateKey: Int(fps),
                AVVideoMaxKeyFrameIntervalKey: Int(fps),
                AVVideoAllowFrameReorderingKey: false,
            ],
        ])
        let info_format = try live_metadata._00200_info_format()
        let still_format = try live_metadata._00201_still_format()
        let info = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: info_format)
        let still = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: still_format)
        let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: nil)

        for input in [video, info, still] {
            input.expectsMediaDataInRealTime = false
            guard writer.canAdd(input) else { throw maker_error("could not set up the movie writer") }
            writer.add(input)
        }

        guard writer.startWriting() else {
            throw maker_error("could not start the movie: \(writer.error?.localizedDescription ?? "unknown")")
        }
        writer.startSession(atSourceTime: .zero)

        let key_time = CMTimeConvertScale(CMTime(value: CMTimeValue(key_frame), timescale: fps), timescale: 600, method: .roundHalfAwayFromZero)
        try _00112_wait(still, writer, "cover marker")
        guard still.append(try live_metadata._00211_still_sample(still_format, at: key_time)) else {
            throw maker_error("could not write the key photo time: \(writer.error?.localizedDescription ?? "unknown")")
        }
        still.markAsFinished()

        let reader = try AVAssetReader(asset: composition)
        let output = AVAssetReaderVideoCompositionOutput(
            videoTracks: [track],
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        )
        output.videoComposition = video_composition
        guard reader.canAdd(output) else { throw maker_error("could not read the video") }
        reader.add(output)
        guard reader.startReading() else {
            throw maker_error("could not read the video: \(reader.error?.localizedDescription ?? "unknown")")
        }

        let frame_duration = CMTime(value: 1, timescale: fps)
        var written = 0

        while written < frames, let sample = output.copyNextSampleBuffer() {
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMTime(value: CMTimeValue(written), timescale: fps)
            try _00112_wait(video, writer, "video frame \(written)")
            guard pixels.append(buffer, withPresentationTime: time) else {
                throw maker_error("could not write frame \(written): \(writer.error?.localizedDescription ?? "unknown")")
            }
            try _00112_wait(info, writer, "metadata frame \(written)")
            guard info.append(try live_metadata._00210_info_sample(info_format, at: time, lasting: frame_duration)) else {
                throw maker_error("could not write frame \(written) metadata: \(writer.error?.localizedDescription ?? "unknown")")
            }
            written += 1
            if written % 10 == 0 || written == frames { report("frame \(written)/\(frames)") }
        }
        reader.cancelReading()
        guard written > key_frame else { throw maker_error("the video gave \(written) frames, too few for the key photo") }

        report("finishing movie")
        video.markAsFinished()
        info.markAsFinished()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            writer.finishWriting { done.resume() }
        }
        guard writer.status == .completed else {
            throw maker_error("could not finish the movie: \(writer.error?.localizedDescription ?? "unknown")")
        }
        return key_time
    }

    static func _00111_content_identifier(_ id: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = .quickTimeMetadataContentIdentifier
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        item.value = id as NSString
        return item
    }

    static func _00112_wait(_ input: AVAssetWriterInput, _ writer: AVAssetWriter, _ step: String) throws {
        let deadline = Date().addingTimeInterval(15)
        while !input.isReadyForMoreMediaData {
            if writer.status == .failed {
                throw maker_error("the movie writer failed at \(step): \(writer.error?.localizedDescription ?? "unknown")")
            }
            if Date() > deadline {
                throw maker_error("stuck 15s waiting at \(step) (writer status \(writer.status.rawValue))")
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
    }

    static func _00120_write_still(composition: AVComposition, video_composition: AVVideoComposition,
                                   at time: CMTime, id: String, to url: URL) async throws {
        let generator = AVAssetImageGenerator(asset: composition)
        generator.videoComposition = video_composition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: time).image
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.heic.identifier as CFString, 1, nil) else {
            throw maker_error("could not create the HEIC photo")
        }
        let properties: [CFString: Any] = [
            kCGImagePropertyMakerAppleDictionary: ["17": id],
            kCGImageDestinationLossyCompressionQuality: 0.92,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw maker_error("could not write the HEIC photo") }
    }
}
