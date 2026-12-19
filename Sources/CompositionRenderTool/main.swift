// SPDX-License-Identifier: Apache-2.0
// composition-render: draws one widget file as SVG (or PDF on Apple platforms).
//
//   composition-render [--width N] [--dark] [--background] [--pdf OUT.pdf] [--diagnostics] FILE|-
import CompositionLayout
import CompositionMarkup
import CompositionPDF
import CompositionSVG
import Foundation

var arguments = Array(CommandLine.arguments.dropFirst())
var width = 480.0
var appearance = Appearance.light
var background = false
var pdfPath: String?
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
    default: input = argument
    }
}
guard let input else {
    FileHandle.standardError.write(Data("usage: composition-render [--width N] [--dark] [--background] [--pdf OUT] [--diagnostics] FILE|-\n".utf8))
    exit(2)
}
let source: String
if input == "-" {
    source = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
} else {
    source = (try? String(contentsOfFile: input, encoding: .utf8)) ?? ""
}
let renderer = CompositionRenderer(theme: .standard(appearance), width: width, drawsBackground: background)
do {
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
