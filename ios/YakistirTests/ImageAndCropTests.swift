import CoreGraphics
import Testing
import UIKit
@testable import Yakistir

@Suite("Crop math")
struct CropMathTests {
    let full = CGRect(x: 0, y: 0, width: 1, height: 1)

    @Test func moveStaysInside() {
        let r = CropMath.moved(CGRect(x: 0.5, y: 0.5, width: 0.4, height: 0.4), dx: 0.5, dy: -0.9)
        #expect(r == CGRect(x: 0.6, y: 0, width: 0.4, height: 0.4))
    }

    @Test func resizeClampsToImage() {
        let r = CropMath.resized(full, corner: .topLeft, dx: -0.2, dy: -0.2, minSize: 0.08)
        #expect(r == full)
    }

    @Test func resizeKeepsMinimumSize() {
        let r = CropMath.resized(CGRect(x: 0.2, y: 0.2, width: 0.3, height: 0.3), corner: .bottomRight,
                                 dx: -0.5, dy: -0.5, minSize: 0.08)
        #expect(abs(r.width - 0.08) < 1e-9)
        #expect(abs(r.height - 0.08) < 1e-9)
        #expect(r.origin == CGPoint(x: 0.2, y: 0.2))
    }

    @Test func resizeTopRight() {
        let r = CropMath.resized(full, corner: .topRight, dx: -0.25, dy: 0.25, minSize: 0.08)
        #expect(r == CGRect(x: 0, y: 0.25, width: 0.75, height: 0.75))
    }
}

@Suite("Image processing")
struct ImageProcessingTests {
    private func image(_ w: Int, _ h: Int, scale: CGFloat = 1) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
    }

    @Test func downscalesLongSide() {
        let out = ImageProcessing.normalized(image(3000, 1500), maxSide: 1024)
        #expect(out.cgImage?.width == 1024)
        #expect(out.cgImage?.height == 512)
        #expect(out.scale == 1)
    }

    @Test func keepsSmallImages() {
        let out = ImageProcessing.normalized(image(400, 600), maxSide: 1024)
        #expect(out.cgImage?.width == 400)
        #expect(out.cgImage?.height == 600)
    }

    @Test func countsScaleAsPixels() {
        let out = ImageProcessing.normalized(image(800, 600, scale: 3), maxSide: 1024)
        #expect(out.cgImage?.width == 1024)
        #expect(out.cgImage?.height == 768)
    }

    @Test func cropsNormalizedRect() {
        let out = ImageProcessing.crop(image(1000, 2000), to: CGRect(x: 0.1, y: 0.25, width: 0.5, height: 0.5))
        #expect(out.cgImage?.width == 500)
        #expect(out.cgImage?.height == 1000)
    }

    @Test func jpegHasNoGPS() throws {
        let data = try #require(ImageProcessing.normalized(image(200, 200), maxSide: 1024).jpegData(compressionQuality: 0.9))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        #expect(props?[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test func blankImageHasNoPerson() async {
        let outcome = await PersonCheck.check(image(600, 900))
        #expect(outcome == .noPerson || outcome == .unavailable)
    }
}

@Suite("Number field")
struct NumberFieldTests {
    @Test(arguments: [("170", 170.0), ("70,5", 70.5), ("70.5", 70.5), (" 61 ", 61.0)])
    func parses(text: String, value: Double) {
        #expect(NumberField.parse(text) == value)
    }

    @Test func emptyOrInvalid() {
        #expect(NumberField.parse("") == nil)
        #expect(NumberField.parse("abc") == nil)
    }

    @Test func formats() {
        #expect(NumberField.format(170) == "170")
        #expect(NumberField.format(70.5) == "70,5")
    }
}

@Suite("Crop math corners")
struct CropMathCornerTests {
    @Test func topLeftPastOppositeCornerStops() {
        let r = CropMath.resized(CGRect(x: 0.2, y: 0.2, width: 0.3, height: 0.3), corner: .topLeft,
                                 dx: 0.9, dy: 0.9, minSize: 0.08)
        #expect(abs(r.maxX - 0.5) < 1e-9)
        #expect(abs(r.maxY - 0.5) < 1e-9)
        #expect(abs(r.width - 0.08) < 1e-9)
    }
}
