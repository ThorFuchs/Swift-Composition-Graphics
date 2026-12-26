// SPDX-License-Identifier: Apache-2.0
#if canImport(Typography)
import CompositionLayout
import CompositionSVG
import Foundation
import Typography

/// Draws the text of a scene as glyph paths of the faces `UIFontMetrics` measures, Source Sans 3
/// and Cascadia Mono, so that an SVG looks the same in every viewer.
///
/// ```swift
/// let result = try CompositionRenderer(width: 480).layout(markup: source)
/// let svg = SVGWriter().svg(TextOutliner().outlined(result.scene))
/// ```
///
/// Glyphs stand where the layout measured them, without kerning or ligatures, exactly like the
/// PDF. Each run keeps its words as an `aria-label`, but its text can no longer be selected.
/// Characters the faces do not have, such as emoji or Chinese, stay text. So does a scene in Inter
/// when the app does not link the Sans pack of Swift-Fonts.
public struct TextOutliner: TextOutlining {
    /// An outliner for the bundled faces.
    public init() {}

    /// `scene` with its text as paths.
    public func outlined(_ scene: Scene) -> Scene {
        var glyphs: [GlyphKey: [GlyphPathElement]?] = [:]
        var scene = scene
        scene.items = items(scene.items, scene.sansFamily, &glyphs)
        return scene
    }

    /// The characters of `scene` that the bundled faces do not have; ``outlined(_:)`` leaves them as text.
    public func uncovered(in scene: Scene) -> Set<Unicode.Scalar> {
        var found = Set<Unicode.Scalar>()
        func visit(_ items: [SceneItem]) {
            for item in items {
                switch item {
                case .path, .shaded, .filled, .image, .drawing: break
                case .text(let text):
                    let face = UIFontMetrics.face(text.font, of: scene.sansFamily)
                    found.formUnion(text.text.unicodeScalars.filter { !face.covers($0) && $0.value >= 0x20 })
                case .group(let children, _, _), .labeled(let children, _): visit(children)
                }
            }
        }
        visit(scene.items)
        return found
    }

    /// The faces by PostScript name, checked against the name the layout's metrics carry.
    static let faces: [String: OutlineFace] = {
        guard let resolver = try? FaceResolver.bundled() else { return [:] }
        var out: [String: OutlineFace] = [:]
        for weight in [400, 500, 600, 700] {
            for slope in [FontSlope.upright, .italic] {
                guard let request = try? FaceRequest(.familyID("source-sans-3"), weight: weight, slope: slope, size: 12),
                      let face = try? resolver.outlineFace(request) else { continue }
                out[face.face.postScriptName] = face
            }
        }
        if let request = try? FaceRequest(.familyID("cascadia-mono"), size: 12), let face = try? resolver.outlineFace(request) {
            out[face.face.postScriptName] = face
        }
        // Inter's weights are instances of one file, so they go by the names of the metrics. Without the
        // Sans pack there are none, and the text stays text.
        for weight in [FontWeight.regular, .medium, .semibold, .bold] {
            for italic in [false, true] {
                guard let request = try? FaceRequest(.familyID("inter"), weight: italic && weight == .medium ? 400 : weight.rawValue, slope: italic ? .italic : .upright, size: 12),
                      let face = try? resolver.outlineFace(request) else { continue }
                let name = UIFontMetrics.face(FontSpec(size: 12, weight: weight, italic: italic), of: .inter).postScriptName
                if out[name] == nil { out[name] = face }
            }
        }
        return out
    }()

    struct GlyphKey: Hashable { let face: String; let scalar: Unicode.Scalar }

    func items(_ items: [SceneItem], _ family: UIFontMetrics.Family, _ glyphs: inout [GlyphKey: [GlyphPathElement]?]) -> [SceneItem] {
        var out: [SceneItem] = []
        for item in items {
            switch item {
            case .path, .shaded, .filled, .image, .drawing: out.append(item)
            case .text(let text): out += outlined(text, family, &glyphs)
            case .group(let children, let clip, let source): out.append(.group(self.items(children, family, &glyphs), clip: clip, source: source))
            case .labeled(let children, let label): out.append(.labeled(self.items(children, family, &glyphs), label: label))
            }
        }
        return out
    }

    /// One run: a path of its covered glyphs, and text for each stretch the face does not cover.
    func outlined(_ text: SceneText, _ family: UIFontMetrics.Family, _ glyphs: inout [GlyphKey: [GlyphPathElement]?]) -> [SceneItem] {
        let metrics = UIFontMetrics(family: family)
        let name = UIFontMetrics.face(text.font, of: family).postScriptName
        guard let face = Self.faces[name] else { return [.text(text)] }
        let scale = text.font.size / Double(face.metrics.unitsPerEm)
        var commands: [ScenePath.Command] = []
        var rest: [SceneItem] = []
        var pen = text.origin.x
        var stretch: SceneText?
        func flush() { if let s = stretch { rest.append(.text(s)); stretch = nil } }
        for scalar in text.text.unicodeScalars {
            let width = metrics.width(of: String(scalar), font: text.font)
            let key = GlyphKey(face: name, scalar: scalar)
            let path: [GlyphPathElement]?
            if let known = glyphs[key] { path = known } else { path = (try? face.outline(for: scalar))?.path; glyphs[key] = .some(path) }
            if let path {
                flush()
                append(path, to: &commands, at: Point(x: pen, y: text.origin.y), scale: scale)
            } else if stretch != nil {
                stretch!.text.unicodeScalars.append(scalar)
                stretch!.width += width
            } else {
                stretch = SceneText(text: String(scalar), origin: Point(x: pen, y: text.origin.y), font: text.font, color: text.color, width: width)
            }
            pen += width
        }
        flush()
        guard !commands.isEmpty else { return rest }
        return [.labeled([.path(ScenePath(commands), fill: text.color, stroke: nil)] + rest, label: text.text)]
    }

    func append(_ path: [GlyphPathElement], to commands: inout [ScenePath.Command], at origin: Point, scale: Double) {
        func point(_ p: GlyphPoint) -> Point { Point(x: origin.x + p.x * scale, y: origin.y - p.y * scale) }
        var current = GlyphPoint(x: 0, y: 0)
        for element in path {
            switch element {
            case .move(let p): commands.append(.move(point(p))); current = p
            case .line(let p): commands.append(.line(point(p))); current = p
            case .quadratic(let c, let p):
                let a = GlyphPoint(x: current.x + (c.x - current.x) * 2 / 3, y: current.y + (c.y - current.y) * 2 / 3)
                let b = GlyphPoint(x: p.x + (c.x - p.x) * 2 / 3, y: p.y + (c.y - p.y) * 2 / 3)
                commands.append(.curve(point(a), point(b), point(p))); current = p
            case .cubic(let a, let b, let p): commands.append(.curve(point(a), point(b), point(p))); current = p
            case .close: commands.append(.close)
            }
        }
    }
}
#endif
