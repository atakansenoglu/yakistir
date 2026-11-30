import UIKit
import Vision
import CoreImage

enum ImageProcessing {
    /// Redraws the image upright (orientation applied) with its long side at most `maxSide` pixels.
    /// Redrawing also drops all metadata (EXIF, GPS).
    static func normalized(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let longSide = max(pixelSize.width, pixelSize.height)
        let factor = longSide > maxSide ? maxSide / longSide : 1
        let target = CGSize(width: (pixelSize.width * factor).rounded(), height: (pixelSize.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Crops an upright (scale 1) image to a rect given in normalized coordinates (origin top-left).
    static func crop(_ image: UIImage, to normalizedRect: CGRect) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let r = CGRect(x: normalizedRect.minX * w, y: normalizedRect.minY * h,
                       width: normalizedRect.width * w, height: normalizedRect.height * h).integral
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard !r.isEmpty, let cropped = cg.cropping(to: r) else { return image }
        return UIImage(cgImage: cropped, scale: 1, orientation: .up)
    }

    /// Proposes a crop rect (normalized, origin top-left) around the main foreground subject.
    /// Returns nil when Vision finds nothing (or is unavailable, e.g. on some simulators).
    static func subjectRect(in image: UIImage, padding: CGFloat = 0.04) async -> CGRect? {
        guard let cg = image.cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> CGRect? in
            let request = VNGenerateForegroundInstanceMaskRequest()
            #if targetEnvironment(simulator)
            request.preferCPU()
            #endif
            let handler = VNImageRequestHandler(cgImage: cg, orientation: .up)
            do {
                try handler.perform([request])
                guard let obs = request.results?.first, !obs.allInstances.isEmpty else { return nil }
                let mask = try obs.generateMask(forInstances: obs.allInstances)
                guard let box = boundingBox(of: mask) else { return nil }
                return box.insetBy(dx: -padding, dy: -padding)
                    .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            } catch {
                return nil
            }
        }.value
    }

    /// Removes the background around the main subject (Vision foreground mask), puts it on white and
    /// crops to the subject with a small margin. Returns nil when Vision finds nothing.
    static func cutout(_ image: UIImage, margin: CGFloat = 0.06) async -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            let request = VNGenerateForegroundInstanceMaskRequest()
            #if targetEnvironment(simulator)
            request.preferCPU()
            #endif
            let handler = VNImageRequestHandler(cgImage: cg, orientation: .up)
            do {
                try handler.perform([request])
                guard let obs = request.results?.first, !obs.allInstances.isEmpty else { return nil }
                let masked = try obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler, croppedToInstancesExtent: true)
                let ci = CIImage(cvPixelBuffer: masked)
                guard let subject = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
                let w = CGFloat(subject.width), h = CGFloat(subject.height)
                let pad = max(w, h) * margin
                let size = CGSize(width: w + 2 * pad, height: h + 2 * pad)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.opaque = true
                return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
                    UIColor.white.setFill()
                    ctx.fill(CGRect(origin: .zero, size: size))
                    UIImage(cgImage: subject).draw(in: CGRect(x: pad, y: pad, width: w, height: h))
                }
            } catch {
                return nil
            }
        }.value
    }

    /// Normalized bounding box (origin top-left) of non-zero pixels in a one-channel mask.
    private static func boundingBox(of buffer: CVPixelBuffer) -> CGRect? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let format = CVPixelBufferGetPixelFormatType(buffer)

        func isOn(_ x: Int, _ y: Int) -> Bool {
            let row = base.advanced(by: y * rowBytes)
            switch format {
            case kCVPixelFormatType_OneComponent32Float:
                return row.assumingMemoryBound(to: Float32.self)[x] > 0.5
            case kCVPixelFormatType_OneComponent16Half:
                return row.assumingMemoryBound(to: UInt16.self)[x] & 0x7FFF > 0x3800 // > 0.5 in half
            default:
                return row.assumingMemoryBound(to: UInt8.self)[x] > 127
            }
        }

        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where isOn(x, y) {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: CGFloat(minX) / CGFloat(width), y: CGFloat(minY) / CGFloat(height),
                      width: CGFloat(maxX - minX + 1) / CGFloat(width),
                      height: CGFloat(maxY - minY + 1) / CGFloat(height))
    }
}
