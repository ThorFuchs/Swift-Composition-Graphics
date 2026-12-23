// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionLayout
import Foundation

extension LocalAssets {
    /// The files that `assetBindings` of a specimen catalogue name, read from the catalogue's folder.
    /// Paths stay inside that folder.
    public init(catalogue data: Data, folder: URL) throws {
        self.init()
        for (index, binding) in (try CompositionJSON.decode(data)["assetBindings"]?.array ?? []).enumerated() {
            guard let id = binding["assetID"]?.string, let path = binding["path"]?.string, let kind = binding["kind"]?.string.flatMap(Kind.init(rawValue:)),
                  !path.hasPrefix("/"), !path.split(separator: "/").contains("..") else {
                throw CompositionError(.registry, "catalogueAsset", pointer: "/assetBindings/\(index)")
            }
            let bytes = try Data(contentsOf: folder.appendingPathComponent(path))
            switch kind {
            case .image: try addImage(id, png: bytes)
            case .graphic: try addGraphic(id, svg: String(decoding: bytes, as: UTF8.self))
            }
        }
    }
}
