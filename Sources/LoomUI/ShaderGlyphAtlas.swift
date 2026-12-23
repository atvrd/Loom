import Foundation
import LoomGeometry
import LoomCore

struct LoomGlyphOutlineCell {
    let glyph: String
    let path: CGPath
    let rect: CGRect
    let width: Int
    let height: Int

    init?(glyph: String, font: LoomFont, scale: CGFloat) {
        let label = LoomCoreTextBackend.Label(glyph, font: font)
        let path = LoomCoreTextBackend.outline(of: label.line, centeredIn: label.size.width)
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
    let lines: [LoomShapedLine]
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
        var lines: [LoomShapedLine] = []
        lines.reserveCapacity(glyphs.count)
        for glyph in glyphs {
            let line = LoomCoreTextBackend.line(glyph, font: font, ink: .white)
            let (advance, ascent, descent, ink) = LoomCoreTextBackend.extents(of: line)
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
            LoomCoreTextBackend.draw(line, in: ctx)
        }
        return ctx.makeImage()
    }
}
