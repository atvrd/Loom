import Foundation
import LoomGeometry
import CoreText
import LoomCore

struct LoomGlyphOutlineCell {
    let glyph: String
    let path: CGPath
    let rect: CGRect
    let width: Int
    let height: Int

    init?(glyph: String, font: LoomFont, scale: CGFloat) {
        let label = LoomCoreTextBackend.Label(glyph, font: font)
        let advance = label.size.width
        let line = label.line
        let path = CGMutablePath()
        for case let run as CTRun in CTLineGetGlyphRuns(line) as NSArray {
            let count = CTRunGetGlyphCount(run)
            guard count > 0, let runFont = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] else { continue }
            let ctFont = runFont as! CTFont
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            for i in 0..<count {
                if let outline = CTFontCreatePathForGlyph(ctFont, glyphs[i], nil) {
                    path.addPath(outline, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: positions[i].x - advance / 2, ty: -positions[i].y))
                }
            }
        }
        guard !path.isEmpty else { return nil }
        let ink = path.boundingBoxOfPath.insetBy(dx: -2 / scale, dy: -2 / scale)
        rect = CGRect(x: floor(ink.minX * scale) / scale, y: floor(ink.minY * scale) / scale,
                      width: ceil(ink.width * scale + 1) / scale, height: ceil(ink.height * scale + 1) / scale)
        width = max(1, Int((rect.width * scale).rounded()))
        height = max(1, Int((rect.height * scale).rounded()))
        self.glyph = glyph
        self.path = path
    }
}

@dynamicMemberLookup
struct LoomGlyphAtlasLayout {
    let glyphs: [String]
    let lines: [CTLine]
    let outlines: [LoomGlyphOutlineCell]
    let grid: LoomGlyphAtlasGrid

    subscript<T>(dynamicMember path: KeyPath<LoomGlyphAtlasGrid, T>) -> T { grid[keyPath: path] }

    init?(outlines glyphs: [String], font: LoomFont, scale rawScale: CGFloat) {
        guard !glyphs.isEmpty, let scale = LoomGlyphAtlasGrid.scale(rawScale) else { return nil }
        let cells = glyphs.compactMap { LoomGlyphOutlineCell(glyph: $0, font: font, scale: scale) }
        guard !cells.isEmpty else { return nil }
        let grid = LoomGlyphAtlasGrid(inks: cells.map { ($0.width, $0.height) }, scale: scale)
        guard LoomShaderTextureSpec.valid(grid.pixelWidth, grid.pixelHeight) else { return nil }
        self.glyphs = cells.map(\.glyph)
        lines = []
        outlines = cells
        self.grid = grid
    }

    init?(glyphs: [String], font: LoomFont, scale rawScale: CGFloat) {
        guard !glyphs.isEmpty, let scale = LoomGlyphAtlasGrid.scale(rawScale) else { return nil }
        var minX: CGFloat = 0, maxX: CGFloat = 0, minY: CGFloat = 0, maxY: CGFloat = 0
        var lines: [CTLine] = []
        lines.reserveCapacity(glyphs.count)
        for glyph in glyphs {
            let line = LoomCoreTextBackend.line(glyph, font: font, ink: .white)
            var ascent: CGFloat = 0, descent: CGFloat = 0
            let advance = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
            let ink = CTLineGetImageBounds(line, nil)
            minX = min(minX, ink.isNull ? 0 : ink.minX)
            maxX = max(maxX, advance, ink.isNull ? 0 : ink.maxX)
            minY = min(minY, -descent, ink.isNull ? 0 : ink.minY)
            maxY = max(maxY, ascent, ink.isNull ? 0 : ink.maxY)
            lines.append(line)
        }
        guard let grid = LoomGlyphAtlasGrid(count: glyphs.count, minX: minX, maxX: maxX, minY: minY, maxY: maxY, scale: scale),
              LoomShaderTextureSpec.valid(grid.pixelWidth, grid.pixelHeight) else { return nil }
        self.glyphs = glyphs
        self.lines = lines
        outlines = []
        self.grid = grid
    }

    func cells() -> (byGlyph: [String: LoomAtlasCell], ordered: [LoomAtlasCell]) {
        let ordered = outlines.isEmpty ? glyphs.indices.map { grid.cell(at: $0) }
            : outlines.enumerated().map { grid.cell(at: $0, ink: $1.rect, pixels: ($1.width, $1.height)) }
        return (Dictionary(zip(glyphs, ordered)) { $1 }, ordered)
    }

    func render() -> CGImage? {
        guard let ctx = LoomRasterSpace.context(width: grid.pixelWidth, height: grid.pixelHeight) else { return nil }
        if !outlines.isEmpty {
            ctx.translateBy(x: 0, y: CGFloat(grid.pixelHeight))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            for (i, outline) in outlines.enumerated() {
                let (x, y) = grid.origin(of: i)
                ctx.saveGState()
                ctx.translateBy(x: CGFloat(x), y: CGFloat(y))
                ctx.scaleBy(x: grid.scale, y: grid.scale)
                ctx.translateBy(x: -outline.rect.minX, y: -outline.rect.minY)
                ctx.addPath(outline.path)
                ctx.fillPath()
                ctx.restoreGState()
            }
            return ctx.makeImage()
        }
        ctx.setShouldSmoothFonts(false)
        ctx.setAllowsFontSubpixelPositioning(true)
        ctx.setShouldSubpixelPositionFonts(true)
        ctx.textMatrix = .identity
        ctx.scaleBy(x: grid.scale, y: grid.scale)
        for (i, line) in lines.enumerated() {
            let (x, y) = grid.origin(of: i)
            ctx.textPosition = CGPoint(x: CGFloat(x) / grid.scale, y: CGFloat(grid.pixelHeight - y) / grid.scale)
            CTLineDraw(line, ctx)
        }
        return ctx.makeImage()
    }
}
