// Draws Tinykey 3's input menu badge like Apple's own: a filled 22x16 shape with VI cut out.
//   swift scripts/badge.swift Sources/OpenKey/macOS/InputMethod/Badge.pdf
import AppKit
let size = CGSize(width: 22, height: 16)
var box = CGRect(origin: .zero, size: size)
let c = CGContext(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, mediaBox: &box, nil)!
let line = CTLineCreateWithAttributedString(NSAttributedString(string: "VI",
    attributes: [.font: NSFont.systemFont(ofSize: 11.35, weight: .semibold)]))
let path = CGMutablePath()
path.addRoundedRect(in: box, cornerWidth: 4, cornerHeight: 4)
let text = CGMutablePath()
for run in CTLineGetGlyphRuns(line) as! [CTRun] {
    let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
    for i in 0..<CTRunGetGlyphCount(run) {
        var glyph = CGGlyph(), at = CGPoint()
        CTRunGetGlyphs(run, CFRange(location: i, length: 1), &glyph)
        CTRunGetPositions(run, CFRange(location: i, length: 1), &at)
        if let g = CTFontCreatePathForGlyph(font, glyph, nil) { text.addPath(g, transform: .init(translationX: at.x, y: at.y)) }
    }
}
let b = text.boundingBoxOfPath
// size and position measured from Apple's Simple Telex badge
path.addPath(text, transform: .init(translationX: 10.53 - b.midX, y: box.midY - b.midY))
c.beginPDFPage(nil)
c.addPath(path)
c.fillPath(using: .evenOdd)
c.endPDFPage()
c.closePDF()
