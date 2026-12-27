// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup
import Foundation

/// A checked PNG, ready to be drawn. Only ``LocalAssets`` makes one.
public struct SceneImage: Hashable, Sendable {
    /// The PNG file, without text, times and camera data.
    public let png: Data
    /// The width in pixels.
    public let pixelWidth: Int
    /// The height in pixels.
    public let pixelHeight: Int
    /// The SHA-256 of ``png``, in hexadecimal.
    public let digest: String

    /// Whether both hold the same file.
    public static func == (a: SceneImage, b: SceneImage) -> Bool { a.digest == b.digest }
    /// Hashes the digest.
    public func hash(into hasher: inout Hasher) { hasher.combine(digest) }
}

/// A drawing of another renderer, kept as it is. Only ``LocalAssets`` makes one.
///
/// Its PDF is drawn into a PDF. An SVG shows its SVG as an image, in which nothing runs and nothing is loaded, or its PNG.
public struct SceneDrawing: Hashable, Sendable {
    /// One vector PDF page.
    public let pdf: Data?
    /// The same drawing as SVG.
    public let svg: String?
    /// The same drawing in pixels, for where the others can't be used.
    public let image: SceneImage?
    /// The size in points.
    public let size: Size
    /// The SHA-256 of the files, in hexadecimal.
    public let digest: String

    /// Whether both hold the same files.
    public static func == (a: SceneDrawing, b: SceneDrawing) -> Bool { a.digest == b.digest }
    /// Hashes the digest.
    public func hash(into hasher: inout Hasher) { hasher.combine(digest) }
}

/// Pictures the caller hands over, by ID. A widget names one as `src="asset:ID"`, an R0 request by
/// its `assetID`.
///
/// ```swift
/// var assets = LocalAssets()
/// try assets.addImage("portrait", png: portraitData)
/// try assets.addGraphic("chart", svg: chartSource)
///
/// var renderer = CompositionRenderer(width: 480)
/// renderer.assets = assets
/// let result = try renderer.layout(markup: #"<Image src="asset:portrait" alt="Ada" width={96}/>"#)
/// ```
///
/// The caller reads the bytes; nothing here opens a file or a network connection. Every asset is
/// checked when it is added. Images are PNG. Graphics are a ``Scene``, or a static SVG of shapes
/// that is converted to one, so no foreign markup ever reaches the output.
public struct LocalAssets: Hashable, Sendable {
    /// What an asset is.
    public enum Kind: String, Hashable, Sendable {
        /// Pixels.
        case image
        /// Vector shapes.
        case graphic
    }

    /// How large assets may be.
    public struct Limits: Hashable, Sendable {
        /// The most assets.
        public var count = 256
        /// The most bytes of one PNG or SVG file.
        public var bytes = 8 << 20
        /// The most bytes of all files together.
        public var totalBytes = 32 << 20
        /// The most pixels of one image.
        public var pixels = 1 << 23
        /// The most drawing items of one graphic.
        public var items = 4096

        /// 256 assets, 8 MB each and 32 MB together, 8 megapixels an image and 4,096 items a graphic.
        public init() {}
    }

    /// Why an asset was not added.
    public enum Failure: Error, Hashable, Sendable {
        /// The ID is not 1 to 128 ASCII letters, digits, `.`, `_` or `-`, starting with a letter.
        case invalidID(String)
        /// The ID is taken. Replacing an asset takes ``LocalAssets/remove(_:)`` first.
        case duplicate(String)
        /// A limit is exceeded.
        case oversized(String)
        /// The file is damaged; the text says where.
        case corrupt(String)
        /// The file holds something that is not drawn, such as another format, text in an SVG or a script.
        case unsupported(String)
        /// The file refers to something outside itself.
        case externalReference(String)
    }

    enum Content: Hashable, Sendable { case image(SceneImage), graphic(Scene, digest: String), drawing(SceneDrawing) }

    /// The limits for assets that are added.
    public let limits: Limits
    private(set) var contents: [String: Content] = [:]
    private var sizes: [String: Int] = [:]

    /// No assets.
    public init(limits: Limits = Limits()) { self.limits = limits }

    /// The IDs, sorted.
    public var ids: [String] { contents.keys.sorted() }
    /// Whether there are no assets.
    public var isEmpty: Bool { contents.isEmpty }

    /// The kind of the asset `id`, or nil when there is none.
    public func kind(of id: String) -> Kind? {
        switch contents[id] {
        case .image?: .image
        case .graphic?, .drawing?: .graphic
        case nil: nil
        }
    }

    /// Identifies the assets by ID, kind and content, whatever the order they were added in. It
    /// belongs in every key under which a drawing is cached.
    public var fingerprint: String {
        SHA256.hex(Array(ids.map { id in
            switch contents[id]! {
            case .image(let image): "\(id) image \(image.digest)"
            case .graphic(_, let digest): "\(id) graphic \(digest)"
            case .drawing(let drawing): "\(id) drawing \(drawing.digest)"
            }
        }.joined(separator: "\n").utf8))
    }

    /// Adds a PNG after checking its structure, checksums, size and pixel data.
    public mutating func addImage(_ id: String, png: Data) throws(Failure) {
        try check(id, bytes: png.count)
        let image: PNG.Image
        do { image = try PNG.read([UInt8](png), maximumPixels: limits.pixels) } catch {
            switch error {
            case .corrupt(let reason): throw .corrupt(reason)
            case .unsupported(let reason): throw .unsupported(reason)
            case .tooManyPixels: throw .oversized("the image has more than \(limits.pixels) pixels")
            }
        }
        contents[id] = .image(SceneImage(png: Data(image.bytes), pixelWidth: image.width, pixelHeight: image.height, digest: SHA256.hex(image.bytes)))
        sizes[id] = png.count
    }

    /// Adds a static SVG. `rect`, `circle`, `ellipse`, `line`, `polyline`, `polygon`, `path` and `g` with
    /// plain fills, strokes and transforms are converted; anything else is refused.
    public mutating func addGraphic(_ id: String, svg: String) throws(Failure) {
        try check(id, bytes: svg.utf8.count)
        let scene = try StaticSVG.scene(svg, maximumItems: limits.items)
        contents[id] = .graphic(scene, digest: Self.digest(scene))
        sizes[id] = svg.utf8.count
    }

    /// Adds a scene, such as one another renderer made.
    public mutating func addGraphic(_ id: String, scene: Scene) throws(Failure) {
        try check(id, bytes: 0)
        guard scene.size.width.isFinite, scene.size.height.isFinite, scene.size.width > 0, scene.size.height > 0 else { throw .corrupt("the scene has no size") }
        guard SceneItem.count(scene.items) <= limits.items else { throw .oversized("the graphic has more than \(limits.items) items") }
        contents[id] = .graphic(scene, digest: Self.digest(scene))
    }

    /// Adds a drawing of another renderer as it is, such as a chart, with all its text. It counts as a graphic.
    ///
    /// Every output needs a file that it can show: a PDF takes `pdf` or `png`, an SVG takes `svg` or `png`.
    /// A drawing is shown at most at its own size, so that its words don't become larger than those around it.
    /// The files are not converted. The SVG becomes an image of its own, so its links do nothing and its IDs can't meet
    /// others. In an image nothing runs and nothing is loaded, so an SVG with a script or an address outside the file
    /// would miss a part, and is an error here. So is a file that a viewer can't show, such as a cut off PDF, one with
    /// several pages or an SVG that is not well-formed. Nothing is added then, and the other assets stay.
    public mutating func addDrawing(_ id: String, pdf: Data? = nil, svg: String? = nil, png: Data? = nil, size: Size) throws(Failure) {
        try check(id, bytes: (pdf?.count ?? 0) + (svg?.utf8.count ?? 0) + (png?.count ?? 0))
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { throw .corrupt("the drawing has no size") }
        guard png != nil || (pdf != nil && svg != nil) else { throw .unsupported("a drawing needs a PNG, or both a PDF and an SVG") }
        if let pdf { try DrawingFiles.check(pdf: pdf) }
        if let svg { try DrawingFiles.check(svg: svg) }
        var image: SceneImage?
        if let png {
            var checked = LocalAssets(limits: limits)
            try checked.addImage(id, png: png)
            if case .image(let made)? = checked.contents[id] { image = made }
        }
        let parts = [pdf.map(Self.digest) ?? "-", svg.map { Self.digest(Data($0.utf8)) } ?? "-", image?.digest ?? "-", "\(size.width) \(size.height)"]
        contents[id] = .drawing(SceneDrawing(pdf: pdf, svg: svg, image: image, size: size, digest: SHA256.hex(Array(parts.joined(separator: "\n").utf8))))
        sizes[id] = (pdf?.count ?? 0) + (svg?.utf8.count ?? 0) + (png?.count ?? 0)
    }

    /// Removes the asset `id`, if there is one.
    public mutating func remove(_ id: String) { contents[id] = nil; sizes[id] = nil }

    private func check(_ id: String, bytes new: Int) throws(Failure) {
        let letters = Array(id.utf8)
        func isLetter(_ b: UInt8) -> Bool { (0x41...0x5A).contains(b) || (0x61...0x7A).contains(b) }
        guard (1...128).contains(letters.count), isLetter(letters[0]),
              letters.allSatisfy({ isLetter($0) || (0x30...0x39).contains($0) || [0x2E, 0x5F, 0x2D].contains($0) }) else { throw .invalidID(id) }
        guard contents[id] == nil else { throw .duplicate(id) }
        guard contents.count < limits.count else { throw .oversized("there are more than \(limits.count) assets") }
        guard new <= limits.bytes else { throw .oversized("the file has more than \(limits.bytes) bytes") }
        guard sizes.values.reduce(new, +) <= limits.totalBytes else { throw .oversized("the assets have more than \(limits.totalBytes) bytes together") }
    }

    /// The SHA-256 of `data` in hexadecimal.
    package static func digest(_ data: Data) -> String { SHA256.hex([UInt8](data)) }

    /// A digest of what the scene draws. The SVG source is not part of it, so equal drawings match.
    private static func digest(_ scene: Scene) -> String { SHA256.hex(Array("\(scene)".utf8)) }
}

extension SceneItem {
    static func count(_ items: [SceneItem]) -> Int {
        items.reduce(0) { sum, item in
            switch item {
            case .path, .shaded, .filled, .text, .image, .drawing: sum + 1
            case .group(let children, _, _), .labeled(let children, _): sum + 1 + count(children)
            }
        }
    }

    /// The item scaled by `scale` and then moved by `offset`, strokes and text included.
    func transformed(scale: Double, offset: Point) -> SceneItem {
        switch self {
        case .path(let path, let fill, let stroke):
            var stroke = stroke
            stroke?.width *= scale
            if let dash = stroke?.dash { stroke?.dash = dash.map { $0 * scale } }
            return .path(path.transformed(scale: scale, offset: offset), fill: fill, stroke: stroke)
        case .shaded(let path, let top, let bottom):
            return .shaded(path.transformed(scale: scale, offset: offset), top: top, bottom: bottom)
        case .filled(let path, let fill):
            return .filled(path.transformed(scale: scale, offset: offset), fill)
        case .text(var text):
            text.origin = Point(x: text.origin.x * scale + offset.x, y: text.origin.y * scale + offset.y)
            text.font.size *= scale
            text.width *= scale
            return .text(text)
        case .image(let image, let rect):
            return .image(image, in: Rect(x: rect.x * scale + offset.x, y: rect.y * scale + offset.y, width: rect.width * scale, height: rect.height * scale))
        case .drawing(let drawing, let rect):
            return .drawing(drawing, in: Rect(x: rect.x * scale + offset.x, y: rect.y * scale + offset.y, width: rect.width * scale, height: rect.height * scale))
        case .group(let children, let clip, let source):
            return .group(children.map { $0.transformed(scale: scale, offset: offset) }, clip: clip?.transformed(scale: scale, offset: offset), source: source)
        case .labeled(let children, let label):
            return .labeled(children.map { $0.transformed(scale: scale, offset: offset) }, label: label)
        }
    }
}
