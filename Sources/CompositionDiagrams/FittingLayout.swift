// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionLayout
import CompositionTemplates

extension CompositionRenderer {
    /// Lays out a lowered document: the result itself, or the first of its alternatives that has room.
    /// - Returns: The layout, and the result it was made from, whose notes say what was not shown as asked.
    /// - Throws: `CompositionError` `argument.fit`, `outline.fit` or `figure.fit` if nothing has room. A text is never cut.
    ///   A table or a board becomes wider than its frame instead, up to 16,384 points.
    public func layout(_ lowered: ProfileTemplates.Result) throws -> (rendered: RenderedWidget, lowered: ProfileTemplates.Result) {
        guard let height = lowered.maximumHeight else { return (try lowered.widens ? widened(lowered) : layout(lowered.element), lowered) }
        for candidate in [lowered] + lowered.alternatives {
            if let rendered = layout(candidate.element, maximumHeight: height) { return (rendered, candidate) }
        }
        throw CompositionError(.semantic, lowered.fitCode, pointer: "/frame")
    }

    /// The widest drawing, in points.
    static let maximumWidth = 16_384.0

    /// Lays out a table or a board at its width or, if a column has no room there, at the smallest that holds all of them.
    private func widened(_ lowered: ProfileTemplates.Result) throws -> RenderedWidget {
        func attempt(_ width: Double) -> RenderedWidget? {
            var renderer = self
            renderer.width = width
            let rendered = renderer.layout(lowered.element)
            return rendered.diagnostics.contains { $0.code == .overflow } ? nil : rendered
        }
        if let rendered = attempt(width) { return rendered }
        var low = width, high = width, found: RenderedWidget?
        while found == nil {
            guard high < Self.maximumWidth else { throw CompositionError(.semantic, lowered.fitCode, pointer: "/frame/width") }
            low = high
            high = min(Self.maximumWidth, high * 2)
            found = attempt(high)
        }
        while high - low > 2 {
            let middle = ((low + high) / 2).rounded()
            if let rendered = attempt(middle) { found = rendered; high = middle } else { low = middle }
        }
        return found!
    }
}
