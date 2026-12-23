import Foundation
import LoomCore

struct LoomGlyphAtlasSpec: Equatable {
    static let maxGlyphs = 256
    static let fields: Set<String> = ["glyphs", "size", "weight", "design", "features", "font", "digits", "outline", "wrap", "filter"]

    let glyphs: [String]
    let font: FontSpec
    let outline: Bool

    init?(_ fields: LoomRecord) {
        guard case let .string(text)? = fields["glyphs"], !text.isEmpty, text.utf8.count <= 4096 else { return nil }
        for key in fields.keys where !LoomGlyphAtlasSpec.fields.contains(key) { return nil }
        var seen = Set<String>()
        var list: [String] = []
        for character in text {
            let glyph = String(character)
            if seen.insert(glyph).inserted { list.append(glyph) }
        }
        guard list.count <= LoomGlyphAtlasSpec.maxGlyphs else { return nil }
        glyphs = list
        var spec = FontSpec()
        if let size = fields["size"] {
            guard let d = size.asDouble, d.isFinite, d >= 1, d <= 200 else { return nil }
            spec.size = CGFloat(d)
        }
        if let weight = fields["weight"] {
            guard case let .string(w) = weight else { return nil }
            spec.weight = w
        }
        if let style = fields["font"] {
            guard case let .string(s) = style else { return nil }
            spec.style = s
        }
        if let design = fields["design"] { spec.design = FontSpec.designCode(design) }
        if let features = fields["features"] { spec.featureSet = LoomFontFeatures.set(of: features) }
        if let digits = fields["digits"] { spec.digits = digits.isTruthy }
        font = spec
        outline = fields["outline"]?.isTruthy ?? false
    }
}

struct LoomGlyphAtlasGrid {
    let columns: Int
    let rows: Int
    let cellPixels: (width: Int, height: Int)
    let originPixels: (x: Int, y: Int)
    let scale: CGFloat

    var pixelWidth: Int { columns * cellPixels.width }
    var pixelHeight: Int { rows * cellPixels.height }

    static func scale(_ raw: CGFloat) -> CGFloat? { raw.isFinite ? max(1, min(4, raw)) : nil }

    private init(count: Int, cellPixels: (width: Int, height: Int), originPixels: (x: Int, y: Int), scale: CGFloat) {
        columns = max(1, min(count, max(1, 2048 / cellPixels.width), 16))
        rows = (count + columns - 1) / columns
        self.cellPixels = cellPixels
        self.originPixels = originPixels
        self.scale = scale
    }

    init(inks: [(width: Int, height: Int)], scale: CGFloat) {
        let cell = (width: (inks.map(\.width).max() ?? 1) + 2, height: (inks.map(\.height).max() ?? 1) + 2)
        self.init(count: inks.count, cellPixels: cell, originPixels: (1, 1), scale: scale)
    }

    init?(count: Int, minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat, scale: CGFloat) {
        let pad: CGFloat = 1
        let left = Int(((-minX + pad) * scale).rounded(.up))
        let top = Int(((maxY + pad) * scale).rounded(.up))
        let right = Int(((maxX + pad) * scale).rounded(.up))
        let bottom = Int(((-minY + pad) * scale).rounded(.up))
        guard left + right > 0, top + bottom > 0 else { return nil }
        self.init(count: count, cellPixels: (left + right, top + bottom), originPixels: (left, top), scale: scale)
    }

    func origin(of index: Int) -> (x: Int, y: Int) {
        ((index % columns) * cellPixels.width + originPixels.x, (index / columns) * cellPixels.height + originPixels.y)
    }

    func cell(at index: Int) -> LoomAtlasCell {
        let size = (Float(cellPixels.width) / Float(scale), Float(cellPixels.height) / Float(scale))
        let offset = (size.0 / 2 - Float(originPixels.x) / Float(scale), size.1 / 2 - Float(originPixels.y) / Float(scale))
        let (x, y) = origin(of: index)
        return LoomAtlasCell(uv: uv(x - originPixels.x, y - originPixels.y, cellPixels.width, cellPixels.height), size: size, offset: offset)
    }

    func cell(at index: Int, ink: CGRect, pixels: (width: Int, height: Int)) -> LoomAtlasCell {
        let (x, y) = origin(of: index)
        return LoomAtlasCell(uv: uv(x, y, pixels.width, pixels.height), size: (Float(ink.width), Float(ink.height)), offset: (Float(ink.midX), Float(ink.midY)))
    }

    private func uv(_ x: Int, _ y: Int, _ width: Int, _ height: Int) -> [Float] {
        let w = Float(pixelWidth), h = Float(pixelHeight)
        return [Float(x) / w, Float(y) / h, Float(width) / w, Float(height) / h]
    }
}
