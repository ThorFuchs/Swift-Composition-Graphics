// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionLayout
@testable import CompositionReadiness
import CompositionTemplates
import Foundation
import Testing

/// The measured inventory of the 87 specimens: identity, asset discovery and drift.
@Suite struct InventoryTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let cataloguePath = "Examples/Catalog/R0/specimens.json"
    static func data(_ path: String) throws -> Data { try Data(contentsOf: root.appendingPathComponent(path)) }
    static func assets() throws -> LocalAssets { try LocalAssets(catalogue: data(cataloguePath), folder: root.appendingPathComponent("Examples/Catalog/R0")) }
    static let shared = Result { try SpecimenInventory(catalogue: data(cataloguePath), assets: assets()) }

    static func catalogue(_ change: (inout [JSONValue]) -> Void) throws -> Data {
        var object = try #require(CompositionJSON.decode(data(cataloguePath)).object)
        var specimens = try #require(object["specimens"]?.array)
        change(&specimens)
        object["specimens"] = .array(specimens)
        return try CompositionJSON.encode(.object(object))
    }

    static func replacing(_ value: JSONValue, _ key: String, _ new: JSONValue) -> JSONValue {
        var object = value.object ?? [:]
        object[key] = new
        return .object(object)
    }

    @Test func checkedInInventoryIsCurrent() throws {
        let inventory = try Self.shared.get()
        let json = try inventory.json(catalogue: Self.cataloguePath, standalone: "Examples/Catalog/R0/standalone")
        #expect(try json == Self.data("Examples/Catalog/R0/readiness.json"), "run Tools/update_examples.sh")
        #expect(inventory.entries.count == 87 && inventory.missing.isEmpty)
    }

    @Test func checkedInStandaloneRequestsAreCurrent() throws {
        let requests = try Self.shared.get().standaloneRequests()
        let folder = Self.root.appendingPathComponent("Examples/Catalog/R0/standalone")
        for (path, data) in requests { #expect(try Data(contentsOf: folder.appendingPathComponent(path)) == data, "\(path)") }
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }.filter { $0.pathExtension == "json" } ?? []
        #expect(files.count == requests.count, "a standalone request is left over")
    }

    /// The 0.2.0 baseline stays as measured: the current engine may only improve on it.
    @Test func neverFallsBehindTheBaseline() throws {
        let baseline = try CompositionJSON.decode(Self.data("Reports/R0/readiness-0.2.0.json"))
        let entries = Dictionary(uniqueKeysWithValues: try Self.shared.get().entries.map { ($0.id, $0) })
        #expect(baseline["summary"]?["outcomes"]?["rendered"]?.number?.intValue == 66)
        #expect(baseline["summary"]?["outcomes"]?["placeholder"]?.number?.intValue == 20)
        #expect(baseline["summary"]?["outcomes"]?["approximated"]?.number?.intValue == 1)
        for example in baseline["examples"]?.array ?? [] {
            let entry = try #require(entries[example["id"]?.string ?? ""])
            if example["results"]?.array?.allSatisfy({ $0["outcome"]?.string == "rendered" }) == true {
                #expect(entry.results.allSatisfy { $0.outcome == .rendered }, "\(entry.id)")
            }
        }
    }

    @Test func orderHasNoEffectAndAbsentTiersAreListed() throws {
        let reversed = try SpecimenInventory(catalogue: Self.catalogue { $0.reverse() }, assets: Self.assets())
        #expect(reversed.entries.map(\.id) == (try Self.shared.get()).entries.map(\.id))
        let shorter = try SpecimenInventory(catalogue: Self.catalogue { $0.remove(at: 1) }, assets: Self.assets())
        #expect(shorter.entries.count == 86)
        #expect(shorter.missing == ["composition.scalar-card.advanced"])
    }

    @Test func repeatedAndUnknownSpecimensAreRejected() throws {
        #expect(throws: CompositionError.self) { try SpecimenInventory(catalogue: Self.catalogue { $0.append($0[0]) }, assets: Self.assets()) }
        #expect(throws: CompositionError.self) {
            try SpecimenInventory(catalogue: Self.catalogue { $0[0] = Self.replacing($0[0], "id", .string("composition.no-such-card.simple")) }, assets: Self.assets())
        }
        #expect(throws: CompositionError.self) {
            try SpecimenInventory(catalogue: Self.catalogue { $0[0] = Self.replacing($0[0], "tier", .string("expert")) }, assets: Self.assets())
        }
    }

    @Test func aLabelAboutAssetsIsNotAnAsset() throws {
        let source = #"{"schemaVersion":1,"profile":"composition.scalar-card","input":{"title":"\"asset\" assetID sample-image","value":1},"parameters":{},"style":{"tokens":{"color":{"assetID":"sample-image","kind":"image"}}},"frame":{"width":320,"height":200,"unit":"pt"}}"#
        let wire = try CompositionJSON.decode(Data(source.utf8))
        #expect(try CompositionRequest(wire: wire).assetReferences.isEmpty)
        #expect(try AssetBindings(declaredIn: wire).kind(for: "sample-image") == nil)
        let changed = try SpecimenInventory(catalogue: Self.catalogue { $0[0] = Self.replacing($0[0], "request", wire) }, assets: Self.assets())
        #expect(changed.entries[0].isStandalone)
    }

    @Test func nestedAssetsAreFoundInOrder() throws {
        let entries = Dictionary(uniqueKeysWithValues: try Self.shared.get().entries.map { ($0.id, $0) })
        #expect(entries["composition.freeform.showcase"]?.assets.map(\.id) == ["sample-graphic", "sample-image"])
        #expect(entries["composition.figure-grid.showcase"]?.request.assetReferences.count == 4)
        #expect(entries["composition.dashboard-board.advanced"]?.assets.map(\.kind) == [.graphic])
        #expect((try Self.shared.get()).entries.filter { !$0.assets.isEmpty }.count == 20)
    }

    /// Without bindings an engine draws exactly the requests that name no asset, and refuses the others.
    @Test func unconfiguredEnginesRefuseUnboundAssets() throws {
        for entry in try Self.shared.get().entries {
            #expect((entry.unconfigured.outcome == .rejected) == !entry.assets.isEmpty, "\(entry.id)")
            if !entry.assets.isEmpty { #expect(entry.unconfigured.diagnostics == ["semantic asset.missing"]) }
        }
    }

    // MARK: Variants

    static let r0 = root.appendingPathComponent("Examples/Catalog/R0")
    static func tierSets() throws -> TierSets {
        try TierSets(shared.get(), variants: VariantCatalog(contentsOf: r0.appendingPathComponent("variants.json"), inventory: shared.get()))
    }

    @Test func variantsCompleteTheTwoComparisonProfiles() throws {
        let sets = try Self.tierSets()
        #expect(try sets.json() == Self.data("Examples/Catalog/R0/tier-sets.json"), "run Tools/update_examples.sh")
        for profile in ["composition.side-by-side", "composition.before-after"] {
            let choices = try #require(sets.sets.first { $0.profile.rawValue == profile }?.choices)
            #expect(choices.map(\.tier) == ["simple", "advanced", "showcase"])
            #expect(choices.map(\.example) == ["simple", "advanced", "showcase"].map { profile + "." + $0 })
            #expect(choices.map(\.variant) == [nil, profile + ".advanced.asset-free", nil])
        }
        #expect(sets.sets.count + sets.incomplete.count == 29)
        // The originals stay as they were, with their asset.
        let originals = try Self.shared.get().entries.filter { ["composition.side-by-side.advanced", "composition.before-after.advanced"].contains($0.id) }
        #expect(originals.allSatisfy { $0.assets.map(\.id) == ["sample-graphic"] && $0.unconfigured.outcome == .rejected })
    }

    @Test func variantsAreCheckedAgainstTheirOriginals() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("variants-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Self.data("Examples/Catalog/R0/variants/side-by-side/advanced.asset-free.composition.json").write(to: folder.appendingPathComponent("a.json"))
        func load(_ variants: String) throws {
            let file = folder.appendingPathComponent("variants.json")
            try Data(#"{"schemaVersion":1,"variants":[\#(variants)]}"#.utf8).write(to: file)
            _ = try VariantCatalog(contentsOf: file, inventory: Self.shared.get())
        }
        func variant(_ id: String, _ replaces: String) -> String { #"{"id":"\#(id)","replaces":"\#(replaces)","selection":"asset-free","request":"a.json"}"# }
        let good = variant("composition.side-by-side.advanced.asset-free", "composition.side-by-side.advanced")
        try load(good)
        #expect(throws: CompositionError.self) { try load(good + "," + good) }
        // Another profile, an original that needs no variant, and an ID that does not name its original.
        #expect(throws: CompositionError.self) { try load(variant("composition.before-after.advanced.asset-free", "composition.before-after.advanced")) }
        #expect(throws: CompositionError.self) { try load(variant("composition.side-by-side.simple.asset-free", "composition.side-by-side.simple")) }
        #expect(throws: CompositionError.self) { try load(variant("composition.side-by-side.advanced", "composition.side-by-side.advanced")) }
    }
}
