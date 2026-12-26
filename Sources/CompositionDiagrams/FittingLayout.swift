// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionLayout
import CompositionTemplates

extension CompositionRenderer {
    /// Lays out a lowered document: the result itself, or the first of its alternatives that has room.
    /// - Returns: The layout, and the result it was made from, whose notes say what was not shown as asked.
    /// - Throws: `CompositionError` `argument.fit` or `outline.fit` if nothing has room. A text is never cut.
    public func layout(_ lowered: ProfileTemplates.Result) throws -> (rendered: RenderedWidget, lowered: ProfileTemplates.Result) {
        guard let height = lowered.maximumHeight else { return (layout(lowered.element), lowered) }
        for candidate in [lowered] + lowered.alternatives {
            if let rendered = layout(candidate.element, maximumHeight: height) { return (rendered, candidate) }
        }
        throw CompositionError(.semantic, lowered.fitCode, pointer: "/frame")
    }
}
