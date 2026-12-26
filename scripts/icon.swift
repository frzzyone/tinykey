// Tinykey app icon: a keycap shaded from a height field.
// Regenerate from the repo root:
//   swiftc -O scripts/icon.swift -o /tmp/tinykey-icon && /tmp/tinykey-icon /tmp/tinykey.iconset
//   iconutil -c icns /tmp/tinykey.iconset -o Sources/OpenKey/macOS/ModernKey/Resources/Icon.icns
import AppKit
import SwiftUI

let N = 1024
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
typealias V3 = SIMD3<Float>
func norm(_ v: V3) -> V3 { v / (v*v).sum().squareRoot() }
func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(max((x-a)/(b-a), 0), 1); return t*t*(3-2*t) }
func context(_ w: Int, _ h: Int) -> CGContext {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: srgb,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high; return c
}
func save(_ i: CGImage, _ path: String) {
    try! NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

// geometry, y up: the skirt fills the macOS tile, the top face is smaller and pushed back
struct Face { var x: Float, y: Float, w: Float, h: Float, r: Float }
let skirt = Face(x: 512, y: 512, w: 412, h: 412, r: 190)
let top = Face(x: 512, y: 574, w: 304, h: 292, r: 118)
let height: Float = 250, dish: Float = 46
func dist(_ px: Float, _ py: Float, _ t: Float) -> Float {
    func mix(_ a: Float, _ b: Float) -> Float { a + (b-a)*t }
    let r = mix(skirt.r, top.r)
    let qx = abs(px - mix(skirt.x, top.x)) - mix(skirt.w, top.w) + r, qy = abs(py - mix(skirt.y, top.y)) - mix(skirt.h, top.h) + r
    let ox = max(qx, 0), oy = max(qy, 0)
    return (ox*ox + oy*oy).squareRoot() + min(max(qx, qy), 0) - r
}
var z = [Float](repeating: 0, count: N*N)
for j in 0..<N { for i in 0..<N {
    let x = Float(i)+0.5, y = Float(j)+0.5
    if dist(x, y, 1) <= 0 {
        let u = min(abs(x-top.x)/top.w, 1), v = min(abs(y-top.y)/top.h, 1)
        z[j*N+i] = height - dish*(1-u*u)*(1-v*v*v*v)
    } else {
        var lo: Float = -0.6, hi: Float = 1
        for _ in 0..<18 { let m = (lo+hi)/2; if dist(x, y, m) <= 0 { lo = m } else { hi = m } }
        z[j*N+i] = height*lo
    }
} }
// box blur x3 rounds the edges
func blur(_ a: inout [Float], _ r: Int) {
    for _ in 0..<3 { for vertical in [false, true] {
        let s = a, st = vertical ? N : 1, ln = vertical ? 1 : N
        for l in 0..<N {
            func at(_ k: Int) -> Float { s[l*ln + min(max(k, 0), N-1)*st] }
            var sum: Float = 0; for k in -r...r { sum += at(k) }
            for k in 0..<N { a[l*ln+k*st] = sum/Float(2*r+1); sum += at(k+r+1) - at(k-r) }
        }
    } }
}
blur(&z, 9)

func render(legend: CGFloat, weight: NSFont.Weight) -> CGImage {
    // legend mask
    let mc = context(N, N)
    let d = NSFont.systemFont(ofSize: legend, weight: weight).fontDescriptor.withDesign(.rounded)!
    let f = NSFont(descriptor: d, size: legend)! as CTFont
    var ch = Array("V".utf16), g: [CGGlyph] = [0]; CTFontGetGlyphsForCharacters(f, &ch, &g, 1)
    let p = CTFontCreatePathForGlyph(f, g[0], nil)!, b = p.boundingBoxOfPath
    mc.translateBy(x: CGFloat(top.x)-b.midX, y: CGFloat(top.y)-b.midY)
    mc.addPath(p); mc.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); mc.fillPath()
    let mask = mc.data!.assumingMemoryBound(to: UInt8.self)

    let key = norm(V3(-0.42, 0.62, 0.72)), half = norm(key + V3(0, 0, 1))
    let red = V3(0.80, 0.035, 0.03), white = V3(0.95, 0.92, 0.88) // linear light
    let out = context(N, N), px = out.data!.assumingMemoryBound(to: UInt8.self)
    for j in 0..<N { for i in 0..<N {
        func h(_ a: Int, _ b: Int) -> Float { z[min(max(b, 0), N-1)*N + min(max(a, 0), N-1)] }
        let n = norm(V3(h(i-1, j)-h(i+1, j), h(i, j-1)-h(i, j+1), 2))
        let k = (N-1-j)*N+i, m = Float(mask[k*4])/255
        let diff = max((n*key).sum(), 0), sky = 0.5 + 0.5*n.y
        let ao = 0.72 + 0.28*smooth(-0.05, 0.6, h(i, j)/height)
        let s = max((n*half).sum(), 0)
        let spec = 0.10*pow(s, 14) + 0.16*pow(s, 90)
        let albedo = red + (white-red)*m
        var c = albedo*((0.20 + 0.22*sky + 0.80*diff)*ao) + V3(repeating: spec*(1-0.6*m))
        c = c.clamped(lowerBound: V3(repeating: 0), upperBound: V3(repeating: 1))
        for q in 0..<3 { let l = c[q]; px[k*4+q] = UInt8(255*(l <= 0.0031308 ? 12.92*l : 1.055*pow(l, 1/2.4)-0.055) + 0.5) }
        px[k*4+3] = 255
    } }
    // cut to the tile, with the standard soft shadow
    let tile = RoundedRectangle(cornerRadius: 186, style: .continuous).path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath
    let c = context(N, N)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.35))
    c.addPath(tile); c.setFillColor(CGColor(srgbRed: 0.35, green: 0.02, blue: 0.03, alpha: 1)); c.fillPath(); c.restoreGState()
    c.addPath(tile); c.clip(); c.draw(out.makeImage()!, in: CGRect(x: 0, y: 0, width: N, height: N))
    return c.makeImage()!
}
let large = render(legend: 470, weight: .heavy)
func sized(_ p: Int) -> CGImage {
    var img = large, s = N // halve repeatedly: clean downsampling
    while s > p { s /= 2; let c = context(s, s); c.draw(img, in: CGRect(x: 0, y: 0, width: s, height: s)); img = c.makeImage()! }
    return img
}
let a = CommandLine.arguments
try! FileManager.default.createDirectory(atPath: a[1], withIntermediateDirectories: true)
// no 16/32 pt images: macOS 27 fails their shape check and puts them in a grey tile; it scales 128 pt down fine
for p in [128, 256, 512] { for m in [1, 2] { save(sized(p*m), "\(a[1])/icon_\(p)x\(p)\(m == 2 ? "@2x" : "").png") } }
