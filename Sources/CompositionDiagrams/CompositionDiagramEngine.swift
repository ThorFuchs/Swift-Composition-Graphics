// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionLayout
import CompositionMarkup
import CompositionSVG
import CompositionTemplates
import DiagramKit
import Foundation
#if canImport(CoreGraphics) && canImport(CoreText)
import CompositionPDF
#endif

extension DiagramLanguage {
    /// Widget markup: one ChatKit or export-dialect widget, such as `<Card>…</Card>`.
    public static let widget = DiagramLanguage(id: "widget")!
    /// An R0 composition request in JSON, such as a `composition.scalar-card`.
    public static let composition = DiagramLanguage(id: "composition")!
}

/// How a ``CompositionDiagramEngine`` draws: the themes, the default width and the assets that
/// composition requests may name.
public struct CompositionDiagramOptions: Sendable {
    /// The theme for `DiagramAppearance/light`.
    public var lightTheme: WidgetTheme
    /// The theme for `DiagramAppearance/dark`.
    public var darkTheme: WidgetTheme
    /// The width a widget is laid out in when the request sets no `chartSize`, in points.
    /// Composition requests use their frame's width instead.
    public var defaultWidth: Double
    /// The assets that composition requests may name besides ``assets``. They have no artwork and are
    /// drawn as framed placeholders with their alternative text; nothing is ever fetched.
    public var bindings: AssetBindings
    /// Pictures for composition requests, by `assetID`, and for `<Image src="asset:ID">` in widgets.
    /// They need no entry in ``bindings``.
    public var assets = LocalAssets()
    /// Draws the text of the SVG as paths, so that it looks the same in viewers without the fonts;
    /// CompositionOutlines provides one. Nil, the default, keeps selectable text. The PDF always
    /// embeds its fonts and keeps text.
    public var svgTextOutliner: (any TextOutlining)?
    /// How composition requests are finished. Widget markup says itself how it looks.
    public var finish = ProfileTemplates.Finish.refined

    /// Options; by default the built-in themes, 480 points and no assets.
    public init(lightTheme: WidgetTheme = .light, darkTheme: WidgetTheme = .dark, defaultWidth: Double = 480,
                bindings: AssetBindings = .none) {
        self.lightTheme = lightTheme
        self.darkTheme = darkTheme
        self.defaultWidth = defaultWidth
        self.bindings = bindings
    }

    /// The theme for `appearance`.
    public func theme(for appearance: DiagramAppearance) -> WidgetTheme {
        appearance == .dark ? darkTheme : lightTheme
    }

    /// The version of what an engine with these options draws: ``CompositionDiagramEngine/engineVersion``,
    /// and with ``assets`` also their fingerprint, so that a cache keyed by it never shows an older picture.
    public var engineVersion: String {
        assets.isEmpty ? CompositionDiagramEngine.engineVersion : CompositionDiagramEngine.engineVersion + "+assets." + assets.fingerprint
    }

    /// ``bindings`` and the kinds of ``assets``. An ID in both keeps its binding.
    var declared: AssetBindings {
        get throws { try AssetBindings(bindings.all + artwork.all.filter { bindings.kind(for: $0.id) == nil }) }
    }
    /// The kinds of ``assets``.
    var artwork: AssetBindings {
        get throws { try assets.bindings }
    }
}

extension AssetBindings {
    /// No bindings: a request that names an asset is rejected.
    public static var none: AssetBindings { try! AssetBindings([]) }
}

/// A drawn widget before it becomes artwork: the scene, its SVG and the layout's notes.
/// Available on every platform; ``CompositionDiagramEngine/artwork(for:options:)`` adds the PDF
/// on Apple platforms.
public struct CompositionDrawing: Sendable {
    /// The laid-out scene.
    public let scene: Scene
    /// The scene as SVG, with the request's id prefix.
    public let svg: String
    /// What the layout could not draw as written, and what the profile template noted.
    public let diagnostics: [Diagnostic]
    /// Notes of the profile template, for composition requests.
    public let templateNotes: [String]
    /// The widget markup that was laid out: the source itself, or what a profile template made.
    public let markup: String?
    /// The kinds of the template's notes, for composition requests.
    public let limitations: [ProfileTemplates.Limitation]
    /// The widget tree that was laid out.
    public let widget: Widget
}

/// Widget markup and R0 composition requests as Swift-DiagramKit engines, so that Swift-Diagrams
/// draws them next to Mermaid, Vega-Lite and the other engines.
///
/// One class serves both languages; each registration creates an engine for its language.
///
/// ```swift
/// let registry = try DiagramRegistry(CompositionDiagramEngine.registrations)
/// let request = DiagramRequest(language: .widget, source: #"<Card><Text value="Hi"/></Card>"#)
/// let artwork = try await registry.render(request)
/// ```
///
/// - `DiagramLanguage/widget`: fence `widget`, files `*.widget`. The source is exactly one
///   widget; `DiagramRequest/chartSize` sets the width it is laid out in.
/// - `DiagramLanguage/composition`: fence `composition`, files `*.composition.json`. The source
///   is an R0 request; its frame sets the width.
///
/// Everything is drawn natively, off the main actor: no WebKit, JavaScript or network. Both
/// appearances are drawn with the theme of ``CompositionDiagramOptions``.
///
/// `DiagramRequest/style` changes that theme: its background, ink, line color, accent and palette, and
/// the font when it is Source Sans 3 or Inter, the two whose metrics the layout has. A color that the
/// markup names, such as `success` or `blue-500`, keeps its meaning. The text size stays with the
/// widget's own scale.
@MainActor
public final class CompositionDiagramEngine: DiagramEngine {
    /// The version of the engine's output. It changes whenever the artwork for an equal request
    /// can change, so it belongs in every persistent cache key.
    public nonisolated static let engineVersion = "composition-graphics-0.11.0"
    /// The package that provides the engine.
    public nonisolated static let packageName = "Swift-Composition-Graphics"

    /// The descriptor of the widget markup engine.
    public nonisolated static let widgetDescriptor = DiagramEngineDescriptor(
        language: .widget, displayName: "Widget", engineVersion: engineVersion, upstreamVersion: "chatkit-widgets",
        package: packageName, fenceNames: ["widget"], fileExtensions: ["widget"], sourceFormat: .text,
        maximumSourceLength: MarkupLimits.standard.maximumScalars, supportsDarkAppearance: true)

    /// The descriptor of the composition request engine.
    public nonisolated static let compositionDescriptor = DiagramEngineDescriptor(
        language: .composition, displayName: "Composition", engineVersion: engineVersion, upstreamVersion: "r0",
        package: packageName, fenceNames: ["composition"], fileExtensions: ["composition.json"], sourceFormat: .json,
        maximumSourceLength: JSONLimits.r0.maxBytes, supportsDarkAppearance: true)

    /// Registrations for both languages with `options`.
    public nonisolated static func registrations(options: CompositionDiagramOptions = CompositionDiagramOptions())
        -> [DiagramRegistry.Registration] {
        [widgetDescriptor, compositionDescriptor].map { descriptor in
            var descriptor = descriptor
            descriptor.engineVersion = options.engineVersion
            return DiagramRegistry.Registration(descriptor: descriptor) { [language = descriptor.language] in
                CompositionDiagramEngine(language: language, options: options)
            }
        }
    }

    /// Registrations for both languages with the default options.
    public nonisolated static var registrations: [DiagramRegistry.Registration] { registrations() }

    /// The language this engine draws.
    public nonisolated let language: DiagramLanguage
    /// How it draws.
    public nonisolated let options: CompositionDiagramOptions

    /// Results that depend on the request alone: artwork and rejected sources.
    private var cache: [DiagramRequest: Result<DiagramArtwork, DiagramError>] = [:]
    private var cacheOrder: [DiagramRequest] = []
    /// The most results ``cached(_:)`` keeps.
    public var cacheLimit = 64

    /// An engine for `language`, which must be `DiagramLanguage/widget` or
    /// `DiagramLanguage/composition`.
    public init(language: DiagramLanguage = .widget, options: CompositionDiagramOptions = CompositionDiagramOptions()) {
        self.language = language
        self.options = options
    }

    /// Draws the request off the main actor.
    public func render(_ request: DiagramRequest) async throws -> DiagramArtwork {
        guard request.language == language else { throw DiagramError.unsupportedLanguage(request.language) }
        if let cached = cache[request] { return try cached.get() }
        let options = options
        let result = await Task.detached(priority: Task.currentPriority) {
            Self.artwork(for: request, options: options)
        }.value
        try Task.checkCancellation()
        if case .failure(let error) = result, error.isTransient { throw error }
        store(result, for: request)
        return try result.get()
    }

    /// The result of an earlier render of an equal request.
    public func cached(_ request: DiagramRequest) -> Result<DiagramArtwork, DiagramError>? {
        cache[request]
    }

    /// Empties the cache.
    public func reset() {
        cache.removeAll()
        cacheOrder.removeAll()
    }

    private func store(_ result: Result<DiagramArtwork, DiagramError>, for request: DiagramRequest) {
        guard cacheLimit > 0 else { return }
        if cache.updateValue(result, forKey: request) == nil { cacheOrder.append(request) }
        while cacheOrder.count > cacheLimit { cache[cacheOrder.removeFirst()] = nil }
    }

    // MARK: Drawing

    /// The registry of R0 profiles, loaded once.
    nonisolated static let registry: Result<ProfileRegistry, DiagramError> = {
        do { return .success(try ProfileRegistry.bundled()) } catch { return .failure(.engine("loading the R0 registry: \(error)")) }
    }()

    /// Lays out and draws a request as SVG, synchronously on the calling thread. Available on
    /// every platform.
    public nonisolated static func drawing(for request: DiagramRequest,
                                           options: CompositionDiagramOptions = CompositionDiagramOptions())
        throws(DiagramError) -> CompositionDrawing {
        if let prefix = request.idPrefix, !SVGWriter.isValidIDPrefix(prefix) {
            throw .invalidOptions("idPrefix must be 1 to 64 ASCII letters, digits, - or _, starting with a letter")
        }
        let theme = try styledTheme(for: request, options: options)
        let rendered: RenderedWidget
        var notes: [String] = []
        var limitations: [ProfileTemplates.Limitation] = []
        var markup: String?
        switch request.language {
        case .widget:
            guard request.source.unicodeScalars.count <= MarkupLimits.standard.maximumScalars else {
                throw .tooLong(limit: MarkupLimits.standard.maximumScalars)
            }
            let width = request.chartSize?.width ?? options.defaultWidth
            guard width.isFinite, width > 0, width <= 16_384 else { throw .invalidOptions("the width must be between 0 and 16384 points") }
            var renderer = CompositionRenderer(theme: theme, width: width)
            renderer.assets = options.assets
            do {
                rendered = try renderer.layout(markup: request.source)
            } catch {
                throw .parse(diagnostic(error, in: request.source))
            }
            markup = request.source
        case .composition:
            let data = Data(request.source.utf8)
            guard data.count <= JSONLimits.r0.maxBytes else { throw .tooLong(limit: JSONLimits.r0.maxBytes) }
            let registry = try registry.get()
            var lowered: ProfileTemplates.Result
            do {
                lowered = try ProfileTemplates(registry: registry, finish: options.finish).lower(json: data, bindings: options.declared, artwork: options.artwork)
            } catch let error as CompositionError {
                throw .parse(diagnostic(error, in: request.source))
            } catch {
                throw .engine("lowering the request: \(error)")
            }
            var renderer = CompositionRenderer(theme: theme, width: lowered.width)
            renderer.assets = options.assets
            do {
                (rendered, lowered) = try renderer.layout(lowered)
            } catch let error as CompositionError {
                throw .parse(diagnostic(error, in: request.source))
            } catch {
                throw .engine("laying out the request: \(error)")
            }
            notes = lowered.notes
            limitations = lowered.limitations
            markup = lowered.markup
        default:
            throw .unsupportedLanguage(request.language)
        }
        let writer = SVGWriter()
        let svgScene = options.svgTextOutliner?.outlined(rendered.scene) ?? rendered.scene
        let svg = request.idPrefix.map { writer.svg(svgScene, idPrefix: $0) } ?? writer.svg(svgScene)
        return CompositionDrawing(scene: rendered.scene, svg: svg, diagnostics: rendered.diagnostics, templateNotes: notes, markup: markup,
                                  limitations: limitations, widget: rendered.widget)
    }

    /// Draws a request synchronously on the calling thread: SVG everywhere, the PDF with
    /// CoreGraphics. Without CoreGraphics the result is `DiagramError/engine(_:)`.
    public nonisolated static func artwork(for request: DiagramRequest,
                                           options: CompositionDiagramOptions = CompositionDiagramOptions())
        -> Result<DiagramArtwork, DiagramError> {
        do throws(DiagramError) {
            let drawing = try drawing(for: request, options: options)
            #if canImport(CoreGraphics) && canImport(CoreText)
            let pdf: Data
            do {
                pdf = try PDFWriter().pdf(drawing.scene)
            } catch PDFWriter.Failure.missingFont(let family) {
                throw DiagramError.engine("the theme draws with \(family); link the product FontPackSans of Swift-Fonts")
            } catch {
                throw DiagramError.engine("drawing the PDF: \(error)")
            }
            return .success(DiagramArtwork(language: request.language, pdf: pdf, svg: drawing.svg,
                                           width: drawing.scene.size.width, height: drawing.scene.size.height,
                                           engineVersion: options.engineVersion))
            #else
            _ = drawing
            throw DiagramError.engine("PDF output needs CoreGraphics; use drawing(for:options:) for SVG")
            #endif
        } catch {
            return .failure(error)
        }
    }

    /// The theme of `options` in the document style of the request.
    nonisolated static func styledTheme(for request: DiagramRequest, options: CompositionDiagramOptions) throws(DiagramError) -> WidgetTheme {
        let theme = options.theme(for: request.appearance)
        guard let style = request.style, !style.isEmpty else { return theme }
        do { try style.validate() } catch let error as DiagramError { throw error } catch { throw .invalidOptions("\(error)") }
        func color(_ value: DiagramColor?) -> RGBA? {
            value.map { RGBA(red: Double($0.red) / 255, green: Double($0.green) / 255, blue: Double($0.blue) / 255, alpha: Double($0.alpha) / 255) }
        }
        let accent = color(style.accent) ?? color(style.palette.first)
        var styled = theme.styled(surface: color(style.background), prose: color(style.ink), border: color(style.lineColor),
                                  accent: accent, series: style.palette.compactMap(color), fontFamily: style.fontFamily)
        // A composition document names no colors. The blue of its charts and bars is the template's word for the accent.
        if request.language == .composition, let accent {
            styled.chart[0] = accent
            styled.hues["blue"] = accent
        }
        let fills = fills(of: style, page: styled.surface)
        if fills.contains(where: { $0 != nil }) {
            // A theme that shares the palette keeps its own colors, but only colors in this list can have a fill.
            if styled.seriesColors.isEmpty { styled.seriesColors = styled.orderedSeriesColors }
            styled.seriesFills = fills
        }
        return styled
    }

    // MARK: Diagnostics

    /// A markup error at its line and column, with the UTF-16 offset DiagramKit counts in.
    nonisolated static func diagnostic(_ error: MarkupError, in source: String) -> DiagramDiagnostic {
        let scalars = source.unicodeScalars
        let end = scalars.index(scalars.startIndex, offsetBy: min(error.location.offset, scalars.count))
        let utf16 = source.utf16.distance(from: source.utf16.startIndex, to: end.samePosition(in: source.utf16) ?? source.utf16.endIndex)
        return DiagramDiagnostic(message: error.message, line: error.location.line, column: error.location.column, utf16Offset: utf16)
    }

    /// A request error with its JSON pointer, and its position when the decoder knows it.
    nonisolated static func diagnostic(_ error: CompositionError, in source: String) -> DiagramDiagnostic {
        var message = "\(error.stage.rawValue) \(error.code)"
        if !error.pointer.isEmpty { message += " at \(error.pointer)" }
        guard let byteOffset = error.byteOffset else { return DiagramDiagnostic(message: message) }
        let utf8 = source.utf8
        let end = utf8.index(utf8.startIndex, offsetBy: min(byteOffset, utf8.count))
        let prefix = String(decoding: utf8[utf8.startIndex..<end], as: UTF8.self)
        let line = prefix.reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
        let column = prefix.unicodeScalars.count - (prefix.unicodeScalars.lastIndex(of: "\n").map { prefix.unicodeScalars.distance(from: prefix.unicodeScalars.startIndex, to: $0) + 1 } ?? 0) + 1
        return DiagramDiagnostic(message: message, line: line, column: column, utf16Offset: prefix.utf16.count)
    }
}

extension LocalAssets {
    /// A binding for each asset, as `ProfileTemplates.lower(_:artwork:)` takes them.
    public var bindings: AssetBindings {
        get throws { try AssetBindings(ids.map { AssetBinding(id: $0, kind: kind(of: $0) == .image ? .image : .graphic) }) }
    }
}
