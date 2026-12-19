// SPDX-License-Identifier: Apache-2.0
// composition-render: draws one widget file as SVG (or PDF on Apple platforms).
//
//   composition-render [--width N] [--dark] [--tokens RESOLVER.json] [--background] [--pdf OUT.pdf] [--diagnostics] FILE|-
//
// --export-tokens prints the built-in theme as a resolver document.
// --tokens reads the widget theme from a DTCG resolver document (see Themes/widget.resolver.json).
import CompositionLayout
import CompositionMarkup
import CompositionPDF
import CompositionSVG
import CompositionTokens
import DesignTokens
import Foundation

var arguments = Array(CommandLine.arguments.dropFirst())
var width = 480.0
var appearance = Appearance.light
var background = false
var pdfPath: String?
var tokensPath: String?
var showDiagnostics = false
var input: String?
while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    switch argument {
    case "--width": width = Double(arguments.isEmpty ? "" : arguments.removeFirst()) ?? width
    case "--dark": appearance = .dark
    case "--background": background = true
    case "--pdf": pdfPath = arguments.isEmpty ? nil : arguments.removeFirst()
    case "--diagnostics": showDiagnostics = true
    case "--export-tokens":
        FileHandle.standardOutput.write(try! WidgetThemeTokens.builtInResolverJSON())
        exit(0)
    case "--tokens": tokensPath = arguments.isEmpty ? nil : arguments.removeFirst()
    default: input = argument
    }
}
guard let input else {
    FileHandle.standardError.write(Data("usage: composition-render [--width N] [--dark] [--tokens RESOLVER.json] [--background] [--pdf OUT] [--diagnostics] FILE|-\n".utf8))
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
    let renderer = CompositionRenderer(theme: theme, width: width, drawsBackground: background)
    let result = try renderer.layout(markup: source)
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
        print(SVGWriter().svg(result.scene), terminator: "")
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
