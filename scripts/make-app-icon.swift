// Regenerate: swift scripts/make-app-icon.swift docs/brand/pixellift-logo-source.png ios/WorkoutApp/WorkoutApp/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Pixel-exact icon: nearest-neighbour resample, every pixel snapped to the
// logo's palette (sampled from the source), so there are no blended edges.
let args = CommandLine.arguments
let src = URL(fileURLWithPath: args[1]), outDir = URL(fileURLWithPath: args[2])
let size = 1024

guard let s = CGImageSourceCreateWithURL(src as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(s, 0, nil) else { fatalError("load") }
let w = img.width, h = img.height
var srcPx = [UInt8](repeating: 0, count: w * h * 4)
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: &srcPx, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))

func px(_ x: Int, _ y: Int) -> (Int, Int, Int) { let i = (y * w + x) * 4; return (Int(srcPx[i]), Int(srcPx[i+1]), Int(srcPx[i+2])) }
// Palette from known spots (fractions of the source size, top-left origin).
func at(_ fx: Double, _ fy: Double) -> (Int, Int, Int) { px(Int(fx * Double(w)), Int(fy * Double(h))) }
let navy = at(0.04, 0.04), blue = at(0.50, 0.505), orange = at(0.763, 0.365)
print("palette navy=\(navy) blue=\(blue) orange=\(orange)")
let palette = [navy, blue, orange]
func nearest(_ c: (Int, Int, Int)) -> Int {
    var best = 0, bestD = Int.max
    for (i, p) in palette.enumerated() {
        let d = (c.0-p.0)*(c.0-p.0) + (c.1-p.1)*(c.1-p.1) + (c.2-p.2)*(c.2-p.2)
        if d < bestD { bestD = d; best = i }
    }
    return best
}

// Class map at output size (nearest source pixel at each output pixel's centre).
var cls = [Int](repeating: 0, count: size * size)
for y in 0..<size { for x in 0..<size {
    let sx = min(w - 1, Int((Double(x) + 0.5) * Double(w) / Double(size)))
    let sy = min(h - 1, Int((Double(y) + 0.5) * Double(h) / Double(size)))
    cls[y * size + x] = nearest(px(sx, sy))
}}

// Snap to straight rectangles: find the logo's real vertical and horizontal
// edges (where the colour class changes, clustered across all rows/columns),
// then fill each grid cell between edges with its majority class.
func edges(transitionsAt pos: (Int) -> Int, length: Int, lines: Int) -> [Int] {
    var hist = [Int](repeating: 0, count: length + 1)
    for p in 1..<length { hist[p] = pos(p) }
    var out = [0]
    var p = 1
    while p < length {
        if hist[p] > lines / 40 {
            // Cluster nearby transitions (within 6 px) into one edge at their weighted centre.
            var sum = 0, wsum = 0, q = p
            while q < length && q - p <= 6 { sum += q * hist[q]; wsum += hist[q]; q += 1 }
            out.append(Int((Double(sum) / Double(wsum)).rounded()))
            p = q
        } else { p += 1 }
    }
    out.append(length)
    return out
}
let xEdges = edges(transitionsAt: { x in (0..<size).reduce(0) { $0 + (cls[$1 * size + x] != cls[$1 * size + x - 1] ? 1 : 0) } }, length: size, lines: size)
let yEdges = edges(transitionsAt: { y in (0..<size).reduce(0) { $0 + (cls[y * size + $1] != cls[(y - 1) * size + $1] ? 1 : 0) } }, length: size, lines: size)
print("x edges \(xEdges)")
print("y edges \(yEdges)")
var snapped = cls
for yi in 0..<(yEdges.count - 1) { for xi in 0..<(xEdges.count - 1) {
    let y0 = yEdges[yi], y1 = yEdges[yi + 1], x0 = xEdges[xi], x1 = xEdges[xi + 1]
    guard y1 > y0, x1 > x0 else { continue }
    var count = [0, 0, 0]
    for y in y0..<y1 { for x in x0..<x1 { count[cls[y * size + x]] += 1 } }
    let major = count.firstIndex(of: count.max()!)!
    for y in y0..<y1 { for x in x0..<x1 { snapped[y * size + x] = major } }
}}
cls = snapped

func write(_ name: String, _ colors: [(Int, Int, Int)]) {
    var out = [UInt8](repeating: 255, count: size * size * 4)
    for i in 0..<(size * size) { let c = colors[cls[i]]; out[i*4] = UInt8(c.0); out[i*4+1] = UInt8(c.1); out[i*4+2] = UInt8(c.2) }
    let octx = CGContext(data: &out, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: cs,
                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let url = outDir.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, octx.makeImage()!, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("write \(name)") }
    print("wrote \(name)")
}
write("AppIcon-1024.png", palette)
write("AppIcon-1024-dark.png", palette)
// Tinted: greyscale on black; the dumbbell light, the progress cell brightest.
write("AppIcon-1024-tinted.png", [(0, 0, 0), (200, 200, 200), (255, 255, 255)])
