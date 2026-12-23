// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import Foundation

/// The variants in `Examples/Catalog/R0/variants.json`: requests that take the place of an original
/// one when a consumer selects them by name. They never count as one of the 87 originals.
public struct VariantCatalog: Sendable {
    public struct Variant: Sendable {
        public let id: String
        /// The ID of the original specimen.
        public let replaces: String
        /// The name a consumer chooses, such as `asset-free`.
        public let selection: String
        /// The request file, relative to the catalogue.
        public let file: String
        public let request: CompositionRequest
        public let unconfigured: SpecimenInventory.Result
        /// Drawn in light and dark without any option.
        public let results: [SpecimenInventory.Result]
    }
    public let variants: [Variant]

    /// Throws for a repeated variant, or one whose original is absent, has another profile or draws without a variant.
    public init(contentsOf file: URL, inventory: SpecimenInventory) throws {
        let root = try CompositionJSON.decode(Data(contentsOf: file))
        let originals = Dictionary(uniqueKeysWithValues: inventory.entries.map { ($0.id, $0) })
        var seen = Set<String>()
        variants = try (root["variants"]?.array ?? []).enumerated().map { index, v in
            func fail(_ code: String) -> CompositionError { CompositionError(.registry, code, pointer: "/variants/\(index)") }
            guard let id = v["id"]?.string, let replaces = v["replaces"]?.string, let selection = v["selection"]?.string, let path = v["request"]?.string,
                  id == replaces + "." + selection else { throw fail("variantIdentity") }
            guard seen.insert(id).inserted else { throw fail("duplicateVariant") }
            guard let original = originals[replaces] else { throw fail("variantOriginal") }
            let request = try CompositionRequest(wire: CompositionJSON.decode(Data(contentsOf: file.deletingLastPathComponent().appendingPathComponent(path))))
            guard request.profile == original.profile, request.assetReferences.isEmpty, !original.isStandalone else { throw fail("variantOriginal") }
            let source = String(decoding: try CompositionJSON.encode(request.wireValue), as: UTF8.self)
            let results = Appearance.allCases.map { SpecimenInventory.svg(source, $0, CompositionDiagramOptions()) }
            return Variant(id: id, replaces: replaces, selection: selection, file: path, request: request, unconfigured: results[0], results: results)
        }
    }
}

/// For each profile, one request per tier that draws completely without assets, if there is one.
///
/// A consumer that shows Simple, Advanced and Showcase together reads `tier-sets.json` and takes
/// every profile in `sets`. A variant is always named as such, next to the original it replaces.
public struct TierSets: Sendable {
    public struct Choice: Sendable {
        public let tier: String
        /// The original specimen.
        public let example: String
        /// The variant that stands in for it, if any.
        public let variant: String?
        /// The request file, relative to `Examples/Catalog/R0`.
        public let request: String
    }
    public let selection: String
    public let sets: [(profile: ProfileID, choices: [Choice])]
    /// Profiles without a complete set, with the tiers they lack.
    public let incomplete: [(profile: ProfileID, missing: [String])]

    public init(_ inventory: SpecimenInventory, variants: VariantCatalog, selection: String = "asset-free") {
        self.selection = selection
        let chosen = Dictionary(uniqueKeysWithValues: variants.variants.filter { v in
            v.selection == selection && v.results.allSatisfy { $0.outcome == .rendered }
        }.map { ($0.replaces, $0) })
        var sets: [(ProfileID, [Choice])] = [], incomplete: [(ProfileID, [String])] = []
        var profiles: [ProfileID] = []
        for entry in inventory.entries where profiles.last != entry.profile { profiles.append(entry.profile) }
        for profile in profiles {
            let choices = inventory.entries.filter { $0.profile == profile }.compactMap { entry -> Choice? in
                if entry.isStandalone { return Choice(tier: entry.tier, example: entry.id, variant: nil, request: "standalone/" + entry.standalonePath) }
                return chosen[entry.id].map { Choice(tier: entry.tier, example: entry.id, variant: $0.id, request: $0.file) }
            }
            if choices.map(\.tier) == SpecimenInventory.tiers { sets.append((profile, choices)) }
            else { incomplete.append((profile, SpecimenInventory.tiers.filter { tier in !choices.contains { $0.tier == tier } })) }
        }
        self.sets = sets
        self.incomplete = incomplete
    }

    public func json() throws -> Data {
        try PrettyJSON.data(.object([
            "schemaVersion": .number(JSONNumber(1)), "selection": .string(selection),
            "sets": .array(sets.map { set in .object(["profile": .string(set.profile.rawValue), "requests": .array(set.choices.map {
                .object(["tier": .string($0.tier), "example": .string($0.example), "variant": $0.variant.map(JSONValue.string) ?? .null, "request": .string($0.request)])
            })]) }),
            "incomplete": .array(incomplete.map { .object(["profile": .string($0.profile.rawValue), "missing": .array($0.missing.map(JSONValue.string))]) }),
        ]))
    }
}
