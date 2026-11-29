import UIKit
import Vision
import os
import CoreML

/// Checks that a profile photo shows one person, roughly full body.
enum PersonCheck {
    enum Outcome: String {
        case passed, noPerson, notFullBody
        /// Vision could not run (e.g. unsupported on this device); treated as passed.
        case unavailable
    }

    /// Minimum share of the image height the person must cover.
    static let minHeightShare: CGFloat = 0.4

    private static let log = Logger(subsystem: "com.atakansenoglu.yakistir", category: "PersonCheck")

    static let warning = "Fotoğrafta tam boy bir kişi bulamadık. Önden, tam boy ve düz arka planlı bir fotoğraf seç."

    static func check(_ image: UIImage) async -> Outcome {
        guard let cg = image.cgImage else { return .unavailable }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return await Task.detached(priority: .userInitiated) { () -> Outcome in
            let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation)
            let rectangles = VNDetectHumanRectanglesRequest()
            rectangles.upperBodyOnly = false
            let pose = VNDetectHumanBodyPoseRequest()
            #if targetEnvironment(simulator)
            rectangles.preferCPU()
            pose.preferCPU()
            #endif
            // Run separately: body pose is unavailable on some devices (and the simulator).
            var ran = false
            var tallest: CGFloat = 0
            do {
                try handler.perform([rectangles])
                ran = true
                // Tallest person box (normalized height).
                tallest = (rectangles.results ?? []).map(\.boundingBox.height).max() ?? 0
            } catch {
                log.error("Human rectangles failed: \(error.localizedDescription, privacy: .public)")
            }
            do {
                try handler.perform([pose])
                ran = true
                // Second opinion: vertical extent of confidently found joints.
                if let body = pose.results?.first, let points = try? body.recognizedPoints(.all) {
                    let ys = points.values.filter { $0.confidence > 0.3 }.map(\.location.y)
                    if let lo = ys.min(), let hi = ys.max() { tallest = max(tallest, hi - lo) }
                }
            } catch {
                log.error("Body pose failed: \(error.localizedDescription, privacy: .public)")
            }
            guard ran else { return .unavailable }

            if tallest == 0 { return .noPerson }
            return tallest >= minHeightShare ? .passed : .notFullBody
        }.value
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

extension VNRequest {
    /// The simulator has no Neural Engine/GPU inference context for Vision; force CPU there.
    func preferCPU() {
        guard let devices = try? supportedComputeStageDevices else { return }
        for (stage, list) in devices {
            if let cpu = list.first(where: { if case .cpu = $0 { return true } else { return false } }) {
                setComputeDevice(cpu, for: stage)
            }
        }
    }
}
