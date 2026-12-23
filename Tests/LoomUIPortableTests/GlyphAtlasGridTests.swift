@testable import LoomUI
import LoomCore
import XCTest

final class GlyphAtlasGridTests: XCTestCase {
    func testSpecKeepsEachGlyphOnceAndRejectsUnknownFields() throws {
        let spec = try XCTUnwrap(LoomGlyphAtlasSpec(LoomRecord(["glyphs": .string("1121"), "size": .int(24), "outline": .bool(true)])))
        XCTAssertEqual(spec.glyphs, ["1", "2"])
        XCTAssertEqual(spec.font.size, 24)
        XCTAssertTrue(spec.outline)
        XCTAssertNil(LoomGlyphAtlasSpec(LoomRecord(["glyphs": .string("")])))
        XCTAssertNil(LoomGlyphAtlasSpec(LoomRecord(["glyphs": .string("1"), "size": .int(900)])))
        XCTAssertNil(LoomGlyphAtlasSpec(LoomRecord(["glyphs": .string("1"), "colour": .string("red")])))
    }

    func testScaleStaysBetweenOneAndFour() {
        XCTAssertEqual(LoomGlyphAtlasGrid.scale(0.5), 1)
        XCTAssertEqual(LoomGlyphAtlasGrid.scale(2), 2)
        XCTAssertEqual(LoomGlyphAtlasGrid.scale(9), 4)
        XCTAssertNil(LoomGlyphAtlasGrid.scale(.infinity))
    }

    func testLineCellsShareOneSizeAndWrapIntoRows() throws {
        let grid = try XCTUnwrap(LoomGlyphAtlasGrid(count: 18, minX: -1, maxX: 9, minY: -3, maxY: 11, scale: 2))
        XCTAssertEqual([grid.columns, grid.rows, grid.pixelWidth, grid.pixelHeight], [16, 2, 384, 64])
        XCTAssertTrue(grid.origin(of: 17) == (24 + 4, 32 + 24))
        XCTAssertEqual(grid.cell(at: 17), LoomAtlasCell(uv: [0.0625, 0.5, 0.0625, 0.5], size: (12, 16), offset: (4, -4)))
    }

    func testWideCellsUseFewerColumns() throws {
        let grid = try XCTUnwrap(LoomGlyphAtlasGrid(count: 5, minX: 0, maxX: 898, minY: 0, maxY: 8, scale: 1))
        XCTAssertEqual([grid.columns, grid.rows], [2, 3])
    }

    func testOutlineCellsKeepTheirOwnInk() {
        let grid = LoomGlyphAtlasGrid(inks: [(14, 6), (6, 14)], scale: 2)
        XCTAssertEqual([grid.columns, grid.rows, grid.pixelWidth, grid.pixelHeight], [2, 1, 32, 16])
        XCTAssertEqual(grid.cell(at: 1, ink: CGRect(x: -1, y: -7, width: 3, height: 7), pixels: (6, 14)),
                       LoomAtlasCell(uv: [17 / 32, 1 / 16, 6 / 32, 14 / 16], size: (3, 7), offset: (0.5, -3.5)))
    }
}
