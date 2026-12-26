// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import CompositionSVG
import DiagramKit
import Foundation
import Testing

/// Overlays and shapes, as widgets and as `composition.freeform` requests.
@Suite struct FreeformTests {
    static func layout(_ markup: String) throws -> RenderedWidget { try CompositionRenderer(width: 400).layout(markup: markup) }

    static func paths(_ items: [SceneItem]) -> [(path: ScenePath, fill: RGBA?, stroke: Stroke?)] {
        items.flatMap { item -> [(path: ScenePath, fill: RGBA?, stroke: Stroke?)] in
            switch item {
            case .path(let path, let fill, let stroke): [(path, fill, stroke)]
            case .group(let children, _, _), .labeled(let children, _): paths(children)
            case .shaded, .filled, .text, .image, .drawing: []
            }
        }
    }

    static func box(_ path: ScenePath) -> [Double] {
        var points: [Point] = []
        for command in path.commands {
            switch command {
            case .move(let p), .line(let p), .curve(_, _, let p): points.append(p)
            case .close: break
            }
        }
        return [points.map(\.x).min() ?? .nan, points.map(\.y).min() ?? .nan, points.map(\.x).max() ?? .nan, points.map(\.y).max() ?? .nan]
    }

    static func freeform(_ input: String, overflow: String = "error") throws -> CompositionDrawing {
        let source = #"{"schemaVersion":1,"profile":"composition.freeform","input":\#(input),"parameters":{"overflow":"\#(overflow)"},"style":{"variant":"plain"},"frame":{"width":400,"height":300,"unit":"pt","padding":0}}"#
        var options = CompositionDiagramOptions()
        try options.assets.addGraphic("g", svg: ##"<svg viewBox="0 0 20 10"><rect width="20" height="10" fill="#abcdef"/></svg>"##)
        try options.assets.addImage("i", png: AssetTests.png())
        return try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source), options: options)
    }

    @Test func shapesDrawTheirGeometry() throws {
        let line = try Self.layout(#"<Shape kind="line" points="10,20 40,5"/>"#)
        #expect(line.scene.size == Size(width: 40, height: 20))
        #expect(Self.paths(line.scene.items).map(\.path.commands) == [[.move(Point(x: 10, y: 20)), .line(Point(x: 40, y: 5))]])
        let polygon = Self.paths(try Self.layout(##"<Shape kind="polygon" points="0,0 24,0 12,30" fill="#112233" strokeWidth={0}/>"##).scene.items)
        #expect(polygon.first?.path.commands.last == .close && polygon.first?.fill == RGBA(0x112233) && polygon.first?.stroke == nil)
        #expect(Self.paths(try Self.layout(#"<Shape kind="polyline" points="0,0 12,20 24,0"/>"#).scene.items).first?.path.commands.last == .line(Point(x: 24, y: 0)))
        // The outline of an ellipse or rectangle stays inside its box.
        #expect(Self.box(Self.paths(try Self.layout(#"<Shape kind="ellipse" width={80} height={40} strokeWidth={2}/>"#).scene.items)[0].path) == [1, 1, 79, 39])
        #expect(Self.box(Self.paths(try Self.layout(#"<Shape kind="rectangle" width={80} height={40} strokeWidth={2}/>"#).scene.items)[0].path) == [1, 1, 79, 39])
    }

    /// Relative commands, shorthands, arcs and numbers without separators.
    @Test(arguments: [
        ("M10 10h20v10H10z", [0.0, 0, 20, 10]), ("m5,5 10,0 0,10-10,0z", [0, 0, 10, 10]), ("M0 0C0 10 10 10 10 0S20-10 20 0", [0, 0, 20, 0]),
        ("M0 0Q5 10 10 0T20 0", [0, 0, 20, 0]), ("M0 10A10 10 0 0 1 20 10", [0, -10, 20, 0]), ("M0 10a10 10 0 1020 0", [0, 0, 20, 10]), ("M.5.5L1e1-2", [0, -2.5, 9.5, 0]),
    ])
    func pathDataIsRead(_ d: String, _ expected: [Double]) throws {
        let result = try Self.layout(#"<Shape kind="path" d="\#(d)"/>"#)
        #expect(result.diagnostics.isEmpty)
        let path = try #require(Self.paths(result.scene.items).first?.path)
        guard case .move(let start)? = path.commands.first else { Issue.record("no start"); return }
        // The layout moves a shape with negative coordinates, so compare from the start on.
        for (a, b) in zip(Self.box(path), expected).enumerated().map({ ($0.element.0 - ($0.offset % 2 == 0 ? start.x : start.y), $0.element.1) }) { #expect(abs(a - b) < 0.01, "\(d): \(path)") }
    }

    @Test(arguments: [
        #"kind="path" d="L1 1""#, #"kind="path" d="M0 0 X""#, #"kind="path" d="M0 0 L1""#, #"kind="path" d="M0 0 L1 1e999""#, #"kind="path""#, #"kind="path" d="M0 0A1 1 0 2 0 3 3""#,
        #"kind="polygon" points="0,0 1,1""#, #"kind="line" points="0,0 1""#, #"kind="ellipse" width={0} height={4}"#, #"kind="star""#, "",
    ])
    func unreadableShapesAreReported(_ attributes: String) throws {
        #expect(try Self.layout("<Shape \(attributes)/>").diagnostics.contains { $0.code == .notYetSupported }, "\(attributes)")
    }

    @Test func overlayChildrenKeepPositionAndOrder() throws {
        let result = try Self.layout(##"""
        <Overlay width={200} height={100}>
          <OverlayItem x={10} y={20}><Shape kind="rectangle" width={50} height={50} fill="#ff0000" strokeWidth={0}/></OverlayItem>
          <OverlayItem x={30} y={40}><Shape kind="polygon" points="-10,-10 10,-10 0,10" fill="#0000ff" strokeWidth={0}/></OverlayItem>
          <OverlayItem x={0} y={0}><Text value="On top"/></OverlayItem>
        </Overlay>
        """##)
        #expect(result.scene.size == Size(width: 200, height: 100) && result.diagnostics.isEmpty)
        let paths = Self.paths(result.scene.items)
        #expect(paths.map(\.fill) == [RGBA(0xFF0000), RGBA(0x0000FF)])
        // Negative coordinates count from the item's position.
        #expect(Self.box(paths[0].path) == [10, 20, 60, 70] && Self.box(paths[1].path) == [20, 30, 40, 50])
        let svg = SVGWriter().svg(result.scene)
        #expect(try #require(svg.range(of: "On top")).lowerBound > (try #require(svg.range(of: "#0000FF", options: .caseInsensitive))).lowerBound)
    }

    @Test func everyNodeKindIsDrawn() throws {
        let nodes = [
            #"{"kind":"text","value":"Label \"quoted\" {x} <b>"}"#, #"{"kind":"divider","length":40}"#, #"{"kind":"divider","length":40,"orientation":"vertical"}"#, #"{"kind":"spacer","size":8}"#,
            #"{"kind":"rectangle","width":40,"height":20,"cornerRadius":4}"#, #"{"kind":"ellipse","width":40,"height":20}"#, #"{"kind":"line","from":{"x":0,"y":0},"to":{"x":40,"y":10}}"#,
            #"{"kind":"polygon","points":[{"x":0,"y":0},{"x":9,"y":0},{"x":0,"y":9}]}"#, #"{"kind":"polyline","points":[{"x":0,"y":0},{"x":9,"y":0},{"x":0,"y":9}]}"#,
            #"{"kind":"path","commands":[{"op":"M","to":{"x":0,"y":0}},{"op":"Q","control":{"x":8,"y":-4},"to":{"x":16,"y":0}},{"op":"C","control1":{"x":20,"y":4},"control2":{"x":26,"y":4},"to":{"x":32,"y":0}},{"op":"Z"}]}"#,
            #"{"kind":"image","width":40,"height":20,"asset":{"assetID":"i","kind":"image","alt":"Square"}}"#, #"{"kind":"graphic","width":40,"height":20,"asset":{"assetID":"g","kind":"graphic","alt":"Bar"}}"#,
            #"{"kind":"component","width":160,"height":100,"request":{"profile":"composition.scalar-card","input":{"title":"Count","value":7},"parameters":{}}}"#,
        ]
        let all = nodes.joined(separator: ",")
        for container in [#"{"kind":"column","children":[\#(all)]}"#, #"{"kind":"grid","columns":2,"children":[\#(all)]}"#, #"{"kind":"row","children":[\#(nodes.prefix(5).joined(separator: ","))]}"#,
                          #"{"kind":"overlay","width":300,"height":250,"children":[\#(nodes.map { #"{"x":20,"y":20,"node":\#($0)}"# }.joined(separator: ","))]}"#] {
            let drawing = try Self.freeform(container)
            #expect(drawing.limitations.isEmpty && drawing.diagnostics.isEmpty, "\(drawing.diagnostics)")
            #expect(drawing.svg.contains("Label &quot;quoted&quot; {x} &lt;b&gt;") || drawing.svg.contains("Label \"quoted\" {x} &lt;b&gt;"))
        }
        let column = try Self.freeform(#"{"kind":"column","children":[\#(all)]}"#)
        #expect(column.svg.contains("#ABCDEF") || column.svg.contains("#abcdef"))
        #expect(column.svg.contains("data:image/png;base64,") && column.svg.contains(">7<"))
    }

    @Test func overflowIsReportedOrClipped() throws {
        let input = #"{"kind":"overlay","width":100,"height":50,"children":[{"x":80,"y":10,"node":{"kind":"rectangle","width":60,"height":20}}]}"#
        for (mode, clips) in [("error", false), ("clip", true)] {
            let drawing = try Self.freeform(input, overflow: mode)
            #expect(drawing.diagnostics.map(\.code) == [.overflow])
            // Nothing is dropped: the shape is there whole, behind a clip only when one was asked for.
            #expect(Self.paths(drawing.scene.items).contains { Self.box($0.path)[2] > 130 })
            #expect(drawing.svg.contains("clip-path") == clips)
        }
    }

    @Test func nestedOverlaysAddTheirPositions() throws {
        let drawing = try Self.freeform(#"{"kind":"overlay","width":200,"height":200,"children":[{"x":50,"y":60,"node":{"kind":"overlay","width":100,"height":100,"children":[{"x":5,"y":6,"node":{"kind":"line","from":{"x":0,"y":0},"to":{"x":10,"y":10}}}]}}]}"#)
        #expect(Self.paths(drawing.scene.items).contains { Self.box($0.path) == [55, 66, 65, 76] })
    }
}
