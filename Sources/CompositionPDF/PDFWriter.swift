// SPDX-License-Identifier: Apache-2.0
#if canImport(CoreGraphics) && canImport(CoreText)
import CoreGraphics
import CoreText
import Foundation
import CompositionLayout

/// Draws a scene into a one-page vector PDF with CoreGraphics and CoreText. Text stays text
/// (searchable and selectable), drawn without kerning in the standard faces that
/// ``StandardFontMetrics`` measures, so the PDF matches the layout exactly.
public struct PDFWriter: Sendable {
    public init() {}

    public enum Failure: Error { case context }

    public func pdf(_ scene: Scene) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: scene.size.width, height: scene.size.height)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw Failure.context }
        context.beginPDFPage(nil)
        draw(scene, in: context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    /// Draws the scene with its top-left corner at the context's origin, y pointing down.
    public func draw(_ scene: Scene, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: 0, y: scene.size.height)
        context.scaleBy(x: 1, y: -1)
        if let background = scene.background {
            context.setFillColor(cgColor(background))
            context.fill(CGRect(x: 0, y: 0, width: scene.size.width, height: scene.size.height))
        }
        draw(scene.items, in: context)
        context.restoreGState()
    }

    func draw(_ items: [SceneItem], in context: CGContext) {
        for item in items {
            switch item {
            case .path(let path, let fill, let stroke):
                let cg = cgPath(path)
                if let fill {
                    context.addPath(cg)
                    context.setFillColor(cgColor(fill))
                    context.fillPath()
                }
                if let stroke {
                    context.addPath(cg)
                    context.setStrokeColor(cgColor(stroke.color))
                    context.setLineWidth(stroke.width)
                    context.setLineCap(stroke.cap == .round ? .round : stroke.cap == .square ? .square : .butt)
                    context.setLineJoin(stroke.roundJoin ? .round : .miter)
                    context.setLineDash(phase: 0, lengths: stroke.dash.map { CGFloat($0) })
                    context.strokePath()
                }
            case .text(let text):
                drawText(text, in: context)
            case .group(let children, let clip, _):
                context.saveGState()
                if let clip {
                    context.addPath(cgPath(clip))
                    context.clip()
                }
                draw(children, in: context)
                context.restoreGState()
            }
        }
    }

    func drawText(_ text: SceneText, in context: CGContext) {
        let font = CTFontCreateWithName(Self.postScriptName(text.font) as CFString, text.font.size, nil)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: cgColor(text.color),
            kCTKernAttributeName: 0 as CFNumber,
            kCTLigatureAttributeName: 0 as CFNumber,
        ]
        guard let string = CFAttributedStringCreate(nil, text.text as CFString, attributes as CFDictionary) else { return }
        let line = CTLineCreateWithAttributedString(string)
        context.saveGState()
        context.textMatrix = .identity
        context.translateBy(x: text.origin.x, y: text.origin.y)
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }

    static func postScriptName(_ font: FontSpec) -> String {
        switch (font.family, font.weight.usesBoldFace, font.italic) {
        case (.mono, false, false): "Courier"
        case (.mono, true, false): "Courier-Bold"
        case (.mono, false, true): "Courier-Oblique"
        case (.mono, true, true): "Courier-BoldOblique"
        case (.sans, false, false): "Helvetica"
        case (.sans, true, false): "Helvetica-Bold"
        case (.sans, false, true): "Helvetica-Oblique"
        case (.sans, true, true): "Helvetica-BoldOblique"
        }
    }

    func cgPath(_ path: ScenePath) -> CGPath {
        let p = CGMutablePath()
        for command in path.commands {
            switch command {
            case .move(let a): p.move(to: CGPoint(x: a.x, y: a.y))
            case .line(let a): p.addLine(to: CGPoint(x: a.x, y: a.y))
            case .curve(let a, let b, let c): p.addCurve(to: CGPoint(x: c.x, y: c.y), control1: CGPoint(x: a.x, y: a.y), control2: CGPoint(x: b.x, y: b.y))
            case .close: p.closeSubpath()
            }
        }
        return p
    }

    func cgColor(_ c: RGBA) -> CGColor {
        CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha)
    }
}
#endif
