// Run from the Flutter project root on macOS: swift tool/export_icons.swift
import CoreGraphics
import Foundation
import ImageIO

let source = URL(fileURLWithPath: "assets/branding/logo.png")
let input = CGImageSourceCreateWithURL(source as CFURL, nil)!
let logo = CGImageSourceCreateImageAtIndex(input, 0, nil)!
precondition(logo.width == logo.height, "Expected a square logo with transparent padding")
let rose = CGColor(srgbRed: 98 / 255, green: 40 / 255, blue: 61 / 255, alpha: 1)

func export(_ path: String, pixels: Int, adaptive: Bool = false) {
    let alpha: CGImageAlphaInfo = adaptive ? .premultipliedLast : .noneSkipLast
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: alpha.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    )!
    let side = CGFloat(pixels)
    if !adaptive {
        context.setFillColor(rose)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    }

    // Match the homepage's optical center. Core Graphics has its origin at bottom left.
    let size = adaptive ? side * 60 / 108 : side
    let pad = (side - size) / 2
    context.interpolationQuality = .high
    context.draw(logo, in: CGRect(
        x: pad + size * 0.007, y: pad + size * 0.017, width: size, height: size
    ))

    // Protect the ends of the signature even with a circular Android mask.
    if adaptive {
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
        for y in 0..<pixels {
            for x in 0..<pixels where bytes[y * context.bytesPerRow + 4 * x + 3] > 0 {
                let radius = hypot(CGFloat(x) + 0.5 - side / 2, CGFloat(y) + 0.5 - side / 2)
                precondition(radius <= side * 33 / 108, "Artwork outside safe zone in \(path)")
            }
        }
    }

    let url = URL(fileURLWithPath: path)
    let output = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(output, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(output), "Failed to write \(path)")
}

export("assets/branding/app-icon.png", pixels: 1024)
let catalog = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
struct IconCatalog: Decodable {
    struct Entry: Decodable {
        let size, scale, filename: String
    }
    let images: [Entry]
}
let entries = try JSONDecoder().decode(
    IconCatalog.self, from: Data(contentsOf: URL(fileURLWithPath: "\(catalog)/Contents.json"))
)
for entry in entries.images {
    let points = Double(entry.size.split(separator: "x")[0])!
    let scale = Double(entry.scale.dropLast())!
    export("\(catalog)/\(entry.filename)", pixels: Int(points * scale))
}

for (density, scale) in [("mdpi", 1.0), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)] {
    let folder = "android/app/src/main/res/mipmap-\(density)"
    export("\(folder)/ic_launcher.png", pixels: Int(48 * scale))
    export("\(folder)/ic_launcher_foreground.png", pixels: Int(108 * scale), adaptive: true)
}
