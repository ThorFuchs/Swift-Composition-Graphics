// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import CompositionTemplates
import DiagramKit
import Foundation

/// What each specimen of the R0 catalogue really draws, measured by drawing it.
///
/// `composition-render --inventory` writes it, `Tools/update_examples.sh` keeps the checked-in copy
/// current, and the tests compare the two. Paths, IDs and order come from the profile registry, so
/// the order of the catalogue file has no effect.
public struct SpecimenInventory: Sendable {
    /// How completely a specimen was drawn.
    public enum Outcome: String, Sendable, CaseIterable {
        /// Everything the request asks for is drawn.
        case rendered
        /// Something is drawn differently from what the request asks for.
        case approximated
        /// A placeholder frame stands in for artwork.
        case placeholder
        /// The request was not admitted, so nothing is drawn.
        case rejected
    }

    /// One drawing of a specimen.
    public struct Result: Sendable {
        public let target: String
        public let appearance: Appearance
        public let outcome: Outcome
        /// Codes of layout diagnostics and template limitations, sorted, without duplicates.
        public let diagnostics: [String]
        /// Codes that describe an intended static state, such as a control drawn as archived.
        public let intended: [String]
    }

    public struct Entry: Sendable {
        public let id: String
        public let profile: ProfileID
        public let tier: String
        /// The request's position in the catalogue, as a JSON pointer.
        public let pointer: String
        public let request: CompositionRequest
        public let assets: [AssetBinding]
        /// Drawn with the files the catalogue names as its assets.
        public let results: [Result]
        /// Drawn by an engine with default options, which has no assets.
        public let unconfigured: Result

        /// Whether the request alone, without any asset, gives a complete drawing.
        public var isStandalone: Bool { assets.isEmpty && results.allSatisfy { $0.outcome == .rendered } && unconfigured.outcome == .rendered }
        /// `side-by-side/simple.composition.json`
        public var standalonePath: String { SpecimenInventory.shortName(profile) + "/" + tier + ".composition.json" }
    }

    public static let tiers = ["simple", "advanced", "showcase"]
    public let engineVersion: String
    public let entries: [Entry]
    /// Specimen IDs the registry expects and the catalogue lacks.
    public let missing: [String]

    static func shortName(_ profile: ProfileID) -> String { String(profile.rawValue.dropFirst("composition.".count)) }

    /// Draws every specimen of catalogue JSON with `assets`. Throws for unknown, repeated or mislabeled specimens.
    public init(catalogue data: Data, assets: LocalAssets) throws {
        let registry = try ProfileRegistry.bundled()
        let catalogue = try SpecimenCatalog(json: data, registry: registry)
        var byID: [String: (index: Int, specimen: SpecimenCatalog.Specimen)] = [:]
        for (index, specimen) in catalogue.specimens.enumerated() {
            guard Self.tiers.contains(specimen.tier), specimen.id == specimen.request.profile.rawValue + "." + specimen.tier else {
                throw CompositionError(.registry, "specimenIdentity", pointer: "/specimens/\(index)/id")
            }
            guard byID.updateValue((index, specimen), forKey: specimen.id) == nil else {
                throw CompositionError(.registry, "duplicateSpecimen", pointer: "/specimens/\(index)/id")
            }
        }
        var options = CompositionDiagramOptions(bindings: catalogue.bindings)
        options.assets = assets
        var entries: [Entry] = [], missing: [String] = []
        for profile in registry.profiles.map(\.id) {
            for tier in Self.tiers {
                let id = profile.rawValue + "." + tier
                guard let (index, specimen) = byID[id] else { missing.append(id); continue }
                entries.append(try Self.measure(specimen, index: index, options: options))
            }
        }
        self.entries = entries
        self.missing = missing
        engineVersion = CompositionDiagramEngine.engineVersion
    }

    static func measure(_ specimen: SpecimenCatalog.Specimen, index: Int, options: CompositionDiagramOptions) throws -> Entry {
        var seen = Set<String>()
        let assets = specimen.request.assetReferences.filter { seen.insert($0.assetID).inserted }
            .map { AssetBinding(id: $0.assetID, kind: $0.kind == .image ? .image : .graphic) }
        let source = String(decoding: try CompositionJSON.encode(specimen.request.wireValue), as: UTF8.self)
        return Entry(id: specimen.id, profile: specimen.request.profile, tier: specimen.tier, pointer: "/specimens/\(index)/request",
                     request: specimen.request, assets: assets,
                     results: Appearance.allCases.map { svg(source, $0, options) }, unconfigured: svg(source, .light, CompositionDiagramOptions()))
    }

    static func svg(_ source: String, _ appearance: Appearance, _ options: CompositionDiagramOptions) -> Result {
        let request = DiagramRequest(language: .composition, source: source, appearance: appearance == .dark ? .dark : .light)
        do {
            let drawing = try CompositionDiagramEngine.drawing(for: request, options: options)
            return classify(drawing, target: "svg", appearance: appearance)
        } catch {
            var code = "\(error)"
            if case .parse(let diagnostic) = error { code = String(diagnostic.message.prefix { $0 != "/" }).replacingOccurrences(of: " at ", with: "") }
            return Result(target: "svg", appearance: appearance, outcome: .rejected, diagnostics: [code], intended: [])
        }
    }

    static func classify(_ drawing: CompositionDrawing, target: String, appearance: Appearance) -> Result {
        let intendedCodes: Set<Diagnostic.Code> = [.archivedControl]
        let codes = drawing.diagnostics.map(\.code)
        // A template can write a frame without any warning, so look at the drawn tree as well.
        let framed = drawing.limitations.contains { $0 == .assetPlaceholder } || codes.contains(.imageNotLoaded) || holdsPlaceholder(drawing.widget)
        let degraded = codes.filter { !intendedCodes.contains($0) }.map(\.rawValue) + drawing.limitations.map { "template." + $0.rawValue }
        return Result(target: target, appearance: appearance,
                      outcome: framed ? .placeholder : degraded.isEmpty ? .rendered : .approximated,
                      diagnostics: Set(degraded).sorted(), intended: Set(codes.filter(intendedCodes.contains).map(\.rawValue)).sorted())
    }

    static func holdsPlaceholder(_ widget: Widget) -> Bool {
        widget.kind == .placeholder || widget.children.contains(where: holdsPlaceholder)
    }

    /// How many specimens have each outcome in every drawing (the worst one counts).
    public func count(_ outcome: Outcome) -> Int {
        let order: [Outcome] = [.rendered, .approximated, .placeholder, .rejected]
        return entries.filter { $0.results.map { order.firstIndex(of: $0.outcome)! }.max() == order.firstIndex(of: outcome)! }.count
    }

    /// The inventory as JSON; `standalone` is the folder that holds the exported requests.
    public func json(catalogue: String, standalone: String) throws -> Data {
        func object(_ r: Result) -> JSONValue {
            .object(["target": .string(r.target), "appearance": .string(r.appearance.rawValue), "outcome": .string(r.outcome.rawValue),
                     "diagnostics": .array(r.diagnostics.map(JSONValue.string)), "intended": .array(r.intended.map(JSONValue.string))])
        }
        func number(_ n: Int) -> JSONValue { .number(JSONNumber(n)) }
        return try PrettyJSON.data(.object([
            "schemaVersion": number(1), "engineVersion": .string(engineVersion), "catalogue": .string(catalogue),
            "summary": .object(["specimens": number(entries.count), "profiles": number(Set(entries.map(\.profile)).count),
                                "standalone": number(entries.filter(\.isStandalone).count),
                                "outcomes": .object(Dictionary(uniqueKeysWithValues: Outcome.allCases.map { ($0.rawValue, number(count($0))) }))]),
            "missing": .array(missing.map(JSONValue.string)),
            "examples": .array(entries.map { e in
                .object(["id": .string(e.id), "profile": .string(e.profile.rawValue), "tier": .string(e.tier), "request": .string(e.pointer),
                         "assets": .array(e.assets.map { .object(["assetID": .string($0.id), "kind": .string($0.kind.rawValue)]) }),
                         "standalone": e.isStandalone ? .string(standalone + "/" + e.standalonePath) : .null,
                         "results": .array(e.results.map(object)), "unconfigured": object(e.unconfigured)])
            }),
        ]))
    }

    /// The requests that draw completely without assets, by relative path.
    public func standaloneRequests() throws -> [String: Data] {
        try Dictionary(uniqueKeysWithValues: entries.filter(\.isStandalone).map { ($0.standalonePath, try PrettyJSON.data($0.request.wireValue)) })
    }
}
