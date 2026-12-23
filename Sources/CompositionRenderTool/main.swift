// SPDX-License-Identifier: Apache-2.0
// composition-render: draws one widget file as SVG (or PDF on Apple platforms).
//
//   composition-render [--width N] [--dark] [--tokens RESOLVER.json] [--background] [--pdf OUT.pdf] [--diagnostics] FILE|-
//
// --outlines draws the text of an SVG as paths, for viewers without the fonts (also with --specimens).
//
// --corpus PATH… lays out every widget in Markdown, text and JSON files and prints counts only.
// --request treats FILE as an R0 composition request and draws it through its profile's template;
//   --markup prints the widget markup the template writes instead of drawing it.
// --specimens CATALOG.json OUTDIR draws every specimen of the catalogue into OUTDIR (SVG, widget
//   markup and an index.html gallery).
// --inventory CATALOG.json prints what every specimen really draws, as JSON; --standalone DIR also
//   writes the requests that need no asset into DIR, one file each.
// --export-tokens prints the built-in theme as a resolver document.
// --tokens reads the widget theme from a DTCG resolver document (see Themes/widget.resolver.json).
import CompositionCore
import CompositionLayout
import CompositionMarkup
import CompositionOutlines
import CompositionPDF
import CompositionReadiness
import CompositionSVG
import CompositionTemplates
import CompositionTokens
import Foundation
#if os(WASI)
import DesignTokensCore
#else
import DesignTokens
#endif

var arguments = Array(CommandLine.arguments.dropFirst())
var width = 480.0
var appearance = Appearance.light
var background = false
var pdfPath: String?
var tokensPath: String?
var corpus = false
var inputs: [String] = []
var showDiagnostics = false
var requestMode = false
var printMarkup = false
var specimensPath: String?
var galleryPath: String?
var inventoryPath: String?
var standalonePath: String?
var answersPath: String?
var tierSetsPath: String?
var outlines = false
var input: String?
while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    switch argument {
    case "--width": width = Double(arguments.isEmpty ? "" : arguments.removeFirst()) ?? width
    case "--dark": appearance = .dark
    case "--background": background = true
    case "--outlines": outlines = true
    case "--tier-sets": tierSetsPath = arguments.isEmpty ? nil : arguments.removeFirst()
    case "--answers": answersPath = arguments.isEmpty ? nil : arguments.removeFirst()
    case "--pdf": pdfPath = arguments.isEmpty ? nil : arguments.removeFirst()
    case "--diagnostics": showDiagnostics = true
    case "--export-tokens":
        FileHandle.standardOutput.write(try! WidgetThemeTokens.builtInResolverJSON())
        exit(0)
    case "--corpus": corpus = true
    case "--request": requestMode = true
    case "--markup": printMarkup = true
    case "--specimens":
        specimensPath = arguments.isEmpty ? nil : arguments.removeFirst()
        galleryPath = arguments.isEmpty ? nil : arguments.removeFirst()
    case "--inventory": inventoryPath = arguments.isEmpty ? nil : arguments.removeFirst()
    case "--standalone": standalonePath = arguments.isEmpty ? nil : arguments.removeFirst()
    case "--tokens": tokensPath = arguments.isEmpty ? nil : arguments.removeFirst()
    default: input = argument; inputs.append(argument)
    }
}
/// The scene as SVG, with outlines when asked for.
@MainActor func svgText(_ scene: Scene) -> String {
    #if canImport(Typography)
    if outlines { return SVGWriter().svg(TextOutliner().outlined(scene)) }
    #endif
    return SVGWriter().svg(scene)
}
if corpus {
    var report = CorpusReport()
    report.scan(inputs, renderer: CompositionRenderer(theme: .standard(appearance), width: width))
    print(report.text(), terminator: "")
    exit(0)
}
if let inventoryPath {
    do {
        let inventory = try SpecimenInventory(catalogue: Data(contentsOf: URL(fileURLWithPath: inventoryPath)))
        let folder = standalonePath ?? (inventoryPath as NSString).deletingLastPathComponent + "/standalone"
        if let standalonePath {
            for (path, data) in try inventory.standaloneRequests() {
                let file = URL(fileURLWithPath: standalonePath).appendingPathComponent(path)
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: file)
            }
        }
        if let tierSetsPath {
            let variants = try VariantCatalog(contentsOf: URL(fileURLWithPath: inventoryPath).deletingLastPathComponent().appendingPathComponent("variants.json"), inventory: inventory)
            try TierSets(inventory, variants: variants).json().write(to: URL(fileURLWithPath: tierSetsPath))
        }
        FileHandle.standardOutput.write(try inventory.json(catalogue: inventoryPath, standalone: folder))
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("\(error)\n".utf8))
        exit(1)
    }
}
if let answersPath, let output = inputs.first {
    do {
        let catalog = try AnswerCatalog(contentsOf: URL(fileURLWithPath: answersPath))
        try FileManager.default.createDirectory(atPath: output, withIntermediateDirectories: true)
        for answer in catalog.answers {
            for width in catalog.widths {
                for appearance in Appearance.allCases {
                    let svg = svgText(try catalog.drawing(answer, width: width, appearance: appearance).scene)
                    let file = URL(fileURLWithPath: output).appendingPathComponent(AnswerCatalog.fileName(answer.id, width: width, appearance: appearance))
                    try Data(svg.utf8).write(to: file)
                }
            }
        }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("\(error)\n".utf8))
        exit(1)
    }
}
if let specimensPath, let galleryPath {
    do {
        let templates = try ProfileTemplates.bundled()
        let catalogue = try SpecimenCatalog(json: Data(contentsOf: URL(fileURLWithPath: specimensPath)), registry: templates.registry)
        let folder = URL(fileURLWithPath: galleryPath)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var html = "<!DOCTYPE html><meta charset=\"utf-8\"><title>Composition specimens</title><body style=\"font:13px sans-serif;background:#eee\">\n"
        for specimen in catalogue.specimens {
            let lowered = try templates.lower(specimen.request)
            let result = CompositionRenderer(theme: .standard(appearance), width: lowered.width, drawsBackground: true).layout(lowered.element)
            let svg = svgText(result.scene)
            try svg.write(to: folder.appendingPathComponent(specimen.id + ".svg"), atomically: true, encoding: .utf8)
            try (lowered.markup + "\n").write(to: folder.appendingPathComponent(specimen.id + ".widget"), atomically: true, encoding: .utf8)
            html += "<figure style=\"display:inline-block;vertical-align:top;margin:8px\"><figcaption>\(specimen.id)</figcaption><img src=\"\(specimen.id).svg\"></figure>\n"
        }
        try html.write(to: folder.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        print("\(catalogue.specimens.count) specimens written to \(galleryPath)")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("\(error)\n".utf8))
        exit(1)
    }
}
guard let input else {
    FileHandle.standardError.write(Data("usage: composition-render [--width N] [--dark] [--tokens RESOLVER.json] [--background] [--outlines] [--pdf OUT] [--diagnostics] [--request [--markup]] FILE|-\n       composition-render --specimens CATALOG.json OUTDIR\n       composition-render --inventory CATALOG.json [--standalone DIR] [--tier-sets OUT.json]\n       composition-render --answers CATALOG.json [--outlines] OUTDIR\n".utf8))
    exit(2)
}
let source: String
if input == "-" {
    source = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
} else {
    source = (try? String(contentsOfFile: input, encoding: .utf8)) ?? ""
}
do {
    var theme = WidgetTheme.standard(appearance)
    if let tokensPath {
        let resolver = try DTCGResolver(data: Data(contentsOf: URL(fileURLWithPath: tokensPath)))
        theme = try WidgetThemeTokens.theme(resolver: resolver, appearance: appearance)
    }
    let result: RenderedWidget
    if requestMode {
        let templates = try ProfileTemplates.bundled()
        let data = Data(source.utf8)
        let lowered = try templates.lower(json: data, bindings: try AssetBindings(declaredIn: CompositionJSON.decode(data)))
        if printMarkup { print(lowered.markup); exit(0) }
        if showDiagnostics { for n in lowered.notes { FileHandle.standardError.write(Data(("template " + n + "\n").utf8)) } }
        result = CompositionRenderer(theme: theme, width: lowered.width, drawsBackground: background).layout(lowered.element)
    } else {
        result = try CompositionRenderer(theme: theme, width: width, drawsBackground: background).layout(markup: source)
    }
    if showDiagnostics {
        for d in result.diagnostics { FileHandle.standardError.write(Data((d.description + "\n").utf8)) }
    }
    if let pdfPath {
        #if canImport(CoreGraphics)
        try PDFWriter().pdf(result.scene).write(to: URL(fileURLWithPath: pdfPath))
        #else
        FileHandle.standardError.write(Data("PDF output needs CoreGraphics\n".utf8))
        exit(1)
        #endif
    } else {
        print(svgText(result.scene), terminator: "")
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
