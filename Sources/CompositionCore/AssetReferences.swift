// SPDX-License-Identifier: Apache-2.0

extension CompositionInstance {
    /// Every asset the instance names, in reading order, repeated IDs included.
    ///
    /// Only the positions where the R0 contract declares an asset are visited: a figure's asset, a
    /// portrait, a graphic slot, a freeform image or graphic, and the same inside nested components.
    /// Text that merely looks like an asset, or a style token with such a name, never counts.
    public var assetReferences: [AssetReference] {
        var found: [AssetReference] = []
        AssetWalk.instance(wireValue) { found.append($0) }
        return found
    }
}

extension CompositionRequest {
    /// Every asset the request names; see ``CompositionInstance/assetReferences``.
    public var assetReferences: [AssetReference] { instance.assetReferences }
}

/// Visits the asset positions of an R0 instance, profile by profile, as the semantic checks do.
enum AssetWalk {
    static func instance(_ wire: JSONValue, _ visit: (AssetReference) -> Void) {
        guard let profile = wire["profile"]?.string.flatMap(ProfileID.init(rawValue:)), let input = wire["input"] else { return }
        func asset(_ value: JSONValue?) {
            if let value, let reference = try? AssetReference(wire: value) { visit(reference) }
        }
        func slot(_ value: JSONValue?) {
            let content = value?["content"]
            if content?["kind"]?.string == "component" { if let request = content?["request"] { instance(request, visit) } }
            else { asset(content?["asset"]) }
        }
        func slots(_ key: String, in value: JSONValue) { value[key]?.array?.forEach { slot($0) } }
        switch profile {
        case .figureCard: asset(input["asset"])
        case .cardCollection: slots("cards", in: input)
        case .sideBySide: slot(input["left"]); slot(input["right"])
        case .beforeAfter: slot(input["before"]); slot(input["after"])
        case .factBoard, .executiveSummary: slots("evidence", in: input)
        case .profileSheet: asset(input["portrait"]); slots("panels", in: input)
        case .explanatoryFigure: slot(input["figure"]); slots("explanations", in: input)
        case .figureGrid: input["figures"]?.array?.forEach { asset($0["asset"]) }
        case .multiPanelFigure: slots("panels", in: input)
        case .dashboardBoard: input["sections"]?.array?.forEach { slots("slots", in: $0) }
        case .freeform: node(input, visit)
        case .scalarCard, .deltaCard, .progressCard, .rangeCard, .trendCard, .comparisonCard, .keyValueCard, .factSheet,
             .statusCard, .checklistCard, .quotationCard, .definitionCard, .calloutCard, .metricStrip, .metricGrid,
             .scorecard, .smallMultiples: break
        }
    }

    static func node(_ value: JSONValue, _ visit: (AssetReference) -> Void) {
        switch value["kind"]?.string {
        case "row"?, "column"?, "grid"?: value["children"]?.array?.forEach { node($0, visit) }
        case "overlay"?: value["children"]?.array?.forEach { if let child = $0["node"] { node(child, visit) } }
        case "image"?, "graphic"?: if let wire = value["asset"], let reference = try? AssetReference(wire: wire) { visit(reference) }
        case "component"?: if let request = value["request"] { instance(request, visit) }
        default: break
        }
    }
}
