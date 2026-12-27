// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup

/// The geometry of a `<Shape>`, in its own coordinates.
struct ShapeSpec {
    var path: ScenePath
    /// What the layout reserves: the geometry, and the origin its coordinates count from.
    var box: (origin: Point, size: Size)

    init?(_ w: Widget) {
        func points() -> [Point]? {
            guard let n = PathData.numbers(w.string("points") ?? ""), n.count >= 4, n.count % 2 == 0 else { return nil }
            return stride(from: 0, to: n.count, by: 2).map { Point(x: n[$0], y: n[$0 + 1]) }
        }
        switch w.string("kind") {
        case "line"?, "polyline"?:
            guard let p = points() else { return nil }
            path = .polygon(p, closed: false)
        case "polygon"?:
            guard let p = points(), p.count >= 3 else { return nil }
            path = .polygon(p, closed: true)
        case "path"?:
            guard let p = w.string("d").flatMap({ PathData.parse($0) }) else { return nil }
            path = p
        case "ellipse"?, "rectangle"?:
            guard let width = Dimension(w["width"])?.resolve(nil), let height = Dimension(w["height"])?.resolve(nil), width > 0, height > 0 else { return nil }
            let inset = min(LayoutEngine.strokeWidth(w), width, height) / 2
            let rect = Rect(x: inset, y: inset, width: width - 2 * inset, height: height - 2 * inset)
            let radius = Dimension(w["cornerRadius"])?.resolve(nil) ?? 0
            path = w.string("kind") == "ellipse" ? .ellipse(in: rect) : .roundedRect(rect, radius: max(0, radius - inset))
            box = (Point(x: 0, y: 0), Size(width: width, height: height))
            return
        default: return nil
        }
        guard let bounds = path.bounds else { return nil }
        let x = min(0, bounds.x), y = min(0, bounds.y)
        box = (Point(x: x, y: y), Size(width: max(0, bounds.maxX) - x, height: max(0, bounds.maxY) - y))
    }
}

extension LocalAssets {
    /// The ID in `src="asset:ID"`.
    static func id(_ w: Widget) -> String? {
        guard let src = w.string("src"), src.hasPrefix("asset:") else { return nil }
        return String(src.dropFirst("asset:".count))
    }

    /// Why an image widget cannot be drawn, or nil when it can.
    func problem(_ w: Widget) -> String? {
        guard let id = Self.id(w) else { return "images are never fetched; a frame stands in" }
        guard let kind = kind(of: id) else { return "there is no local asset \(id); a frame stands in" }
        if let expected = w.string("kind"), expected != kind.rawValue { return "the local asset \(id) is an \(kind.rawValue), not an \(expected); a frame stands in" }
        return nil
    }

    func content(_ w: Widget) -> Content? { problem(w) == nil ? Self.id(w).flatMap { contents[$0] } : nil }

    /// The natural size of an image widget's asset: pixels, or the units of a graphic.
    func size(_ w: Widget) -> Size? {
        switch content(w) {
        case .image(let image)?: Size(width: Double(image.pixelWidth), height: Double(image.pixelHeight))
        case .graphic(let scene, _)?: scene.size
        case .drawing(let drawing)?: drawing.size
        case nil: nil
        }
    }
}

extension LayoutEngine {
    /// The most items that graphics may add to one drawing, however often a request names them.
    static let maximumGraphicItems = 65_536

    static func strokeWidth(_ w: Widget) -> Double { min(64, max(0, w["strokeWidth"]?.number ?? 1.5)) }

    /// `items` under the widget's alternative text.
    func labeled(_ items: [SceneItem], _ w: Widget) -> [SceneItem] {
        guard let alt = w.string("alt"), !alt.isEmpty, !items.isEmpty else { return items }
        return [.labeled(items, label: alt)]
    }

    /// The local asset an image widget names: whole and centered, or with `fit="cover"` filling the frame.
    func drawAsset(_ w: Widget, in rect: Rect) -> [SceneItem]? {
        guard let content = assets.content(w), let natural = assets.size(w) else { return nil }
        guard rect.width > 0, rect.height > 0 else { return [] }
        let covers = w.string("fit") == "cover"
        let x = rect.width / natural.width, y = rect.height / natural.height, scale = covers ? max(x, y) : min(x, y)
        let size = Size(width: natural.width * scale, height: natural.height * scale)
        let place = Rect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
        var items: [SceneItem]
        switch content {
        case .image(let image): items = [.image(image, in: place)]
        case .drawing(let drawing):
            // Its words are part of the picture, so nobody but the caller can make them larger again.
            if scale < 0.9 { note(.reduced, "the drawing is \(Int(natural.width.rounded())) pt wide but shown at \(Int(place.width.rounded())) pt, so its text has \(Int((scale * 100).rounded())) % of its size", w) }
            items = [.drawing(drawing, in: place)]
        case .graphic(let scene, _):
            graphicItems += SceneItem.count(scene.items) + 1
            guard graphicItems <= Self.maximumGraphicItems else {
                note(.imageNotLoaded, "the drawing holds more than \(Self.maximumGraphicItems) items of graphics; a frame stands in", w)
                return nil
            }
            items = scene.items
            if let background = scene.background { items.insert(.path(.roundedRect(Rect(x: 0, y: 0, width: natural.width, height: natural.height), radius: 0), fill: background, stroke: nil), at: 0) }
            items = items.map { $0.transformed(scale: scale, offset: Point(x: place.x, y: place.y)) }
        }
        // A graphic ends at its own edge, a covering picture at the frame, and a radius rounds what is seen.
        let seen = covers ? rect : place, radius = theme.radius(w["radius"]) ?? 0
        if case .image = content, !covers, radius == 0 { return items }
        return [.group(items, clip: .roundedRect(seen, radius: radius), source: nil)]
    }

    /// Children of an overlay at their `x` and `y`, in order.
    func placeOverlay(_ w: Widget, _ rect: Rect) -> [SceneItem] {
        var items: [SceneItem] = [], past = 0.0
        for item in w.children {
            let child = item.name == "overlay-item" && item.children.count == 1 ? item.children[0] : item
            let x = item["x"]?.number ?? 0, y = item["y"]?.number ?? 0
            let size = measure(child, max(rect.width - x, minimumWidth(child)))
            // A shape's coordinates count from the position, also when they are negative.
            let origin = child.kind == .shape ? ShapeSpec(child)?.box.origin ?? Point(x: 0, y: 0) : Point(x: 0, y: 0)
            let frame = Rect(x: rect.x + x + origin.x, y: rect.y + y + origin.y, width: size.width, height: size.height)
            past = max(past, rect.x - frame.x, rect.y - frame.y, frame.maxX - rect.maxX, frame.maxY - rect.maxY)
            items += place(child, in: frame)
        }
        let clips = w.isTrue("clip")
        if past > 0.5 { note(.overflow, "the overlay's children reach \(Int(past.rounded(.up))) pt past its edge\(clips ? " and are clipped" : "")", w) }
        return clips && !items.isEmpty ? [.group(items, clip: .roundedRect(rect, radius: 0), source: nil)] : items
    }

    func drawShape(_ w: Widget, in rect: Rect) -> [SceneItem] {
        guard let shape = ShapeSpec(w) else { return [] }
        let path = shape.path.transformed(scale: 1, offset: Point(x: rect.x - shape.box.origin.x, y: rect.y - shape.box.origin.y))
        let width = Self.strokeWidth(w)
        let stroke = width > 0 ? Stroke(color: theme.color(w["color"]) ?? theme.secondary, width: width, roundJoin: true) : nil
        return labeled([.path(path, fill: theme.background(w["fill"]), stroke: stroke)], w)
    }
}
