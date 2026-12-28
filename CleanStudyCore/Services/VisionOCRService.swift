import Foundation
import UIKit
import Vision
import ImageIO

public enum OCRError: LocalizedError, Sendable {
    case invalidImageData
    case noTextDetected

    public var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return "无法读取图片数据，请重试或换一张截图。"
        case .noTextDetected:
            return "未在图片中识别到清晰的英文或中文文字。"
        }
    }
}

public protocol OCRServiceProtocol: Sendable {
    func recognizeTextBlocks(from imageData: Data) async throws -> [OCRBlock]
}

/// On-device, zero-cost OCR backed by Apple Vision.
public final class VisionOCRService: OCRServiceProtocol, @unchecked Sendable {
    public init() {}

    public func recognizeTextBlocks(from imageData: Data) async throws -> [OCRBlock] {
        guard let uiImage = UIImage(data: imageData),
              let cgImage = uiImage.cgImage else {
            throw OCRError.invalidImageData
        }

        let orientation = CGImagePropertyOrientation(uiImage.imageOrientation)

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let blocks: [OCRBlock] = observations.compactMap { observation in
                    guard let candidate = observation.topCandidates(1).first else { return nil }
                    let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return nil }
                    let box = observation.boundingBox
                    return OCRBlock(
                        text: text,
                        boundingBox: NormalizedRect(
                            x: Double(box.origin.x),
                            y: Double(box.origin.y),
                            width: Double(box.size.width),
                            height: Double(box.size.height)
                        ),
                        confidence: candidate.confidence
                    )
                }

                if blocks.isEmpty {
                    continuation.resume(throwing: OCRError.noTextDetected)
                } else {
                    continuation.resume(returning: blocks)
                }
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["en-US", "zh-Hans"]

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

private extension CGImagePropertyOrientation {
    init(_ uiOrientation: UIImage.Orientation) {
        switch uiOrientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
