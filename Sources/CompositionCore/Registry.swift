import Foundation

/// How a profile is built: one self-contained graphic, an arrangement of slots, or free nodes.
public enum ProfileKind: String, Codable, Sendable, CaseIterable {
    /// One self-contained card, such as a scalar or a status.
    case component
    /// An arrangement of components and assets in named slots, such as a grid or a board.
    case composite
    /// Explicit layout and shape nodes (``FreeformNode``).
    case freeform
}

/// One profile of the R0 catalogue (`Catalogue/R0/profiles.json`).
public struct ProfileDescriptor: Codable, Equatable, Sendable {
    /// The profile's ID, such as `composition.scalar-card`.
    public let id: ProfileID
    /// The display name, such as `Scalar Card`.
    public let name: String
    /// The model the profile belongs to; always `composition`.
    public let modelID: String
    /// The ID of the profile's ``ProfileFamily``.
    public let familyID: String
    /// Whether the profile is a component, a composite or freeform.
    public let kind: ProfileKind
    /// What the profile shows, in one sentence.
    public let intent: String
    /// The schema reference of the profile's input.
    public let inputSchema: String
    /// The schema reference of the profile's parameters.
    public let parametersSchema: String
    /// The schema reference of a whole instance (profile, input, parameters, style).
    public let instanceSchema: String
    /// How the profile is drawn, in short.
    public let recipe: String
    /// The style roles the profile's drawing uses, such as `label` or `surface`.
    public let styleRoles: [String]
    /// The cross-field checks ``CompositionCodec`` applies beyond the schema.
    public let semanticChecks: [String]
    /// The specimen tiers of the catalogue: `simple`, `advanced`, `showcase`.
    public let specimenTiers: [String]
    /// The design status, such as `design-profile-not-admitted`.
    public let status: String
}

/// A semantic family of profiles, such as scalar or record.
public struct ProfileFamily: Codable, Equatable, Sendable {
    /// The family's ID.
    public let id: String
    /// The display name.
    public let name: String
    /// What the family's profiles have in common.
    public let intent: String
}
private struct Catalogue: Decodable { let version:String, profiles:[ProfileDescriptor], families:[ProfileFamily] }

/// Registry of exactly the R0 wire contract, not a general JSON Schema implementation.
/// No schema fetch, plugins, remote $refs, or mutable global registry.
public struct ProfileRegistry: Sendable {
    /// The catalogue version, `R0` or `CP-R0`.
    public let version:String
    /// The 29 profiles, in catalogue order.
    public let profiles:[ProfileDescriptor]
    /// The 11 families, in catalogue order.
    public let families:[ProfileFamily]
    private let byID:[ProfileID:ProfileDescriptor]
    fileprivate let schema:SchemaRegistry
    /// The registry of the pinned R0 catalogue and schemas shipped in the package's resources.
    ///
    /// Loading checks the catalogue's identity, every schema reference and that only the
    /// supported subset of JSON Schema keywords and patterns is used.
    public static func bundled() throws -> Self {
        guard let folder=Bundle.module.url(forResource:"R0",withExtension:nil) else { throw CompositionError(.registry,"missingBundle") }
        func bytes(_ filename:String) throws -> Data { try Data(contentsOf:folder.appendingPathComponent(filename)) }
        let cat=try JSONDecoder().decode(Catalogue.self,from:bytes("profiles.json"))
        var docs=[String:JSONValue]()
        for n in ["common","inputs","parameters","request","freeform"] {
            let v=try CompositionJSON.decode(bytes(n+".schema.json"));guard let id=v["$id"]?.string,id==SchemaRegistry.base+n,docs[id]==nil else { throw CompositionError(.registry,"schemaID") };docs[id]=v
        }
        guard cat.version=="CP-R0" || cat.version=="R0",cat.profiles.count==ProfileID.allCases.count,cat.families.count==11 else { throw CompositionError(.registry,"catalogueIdentity") }
        var byID=[ProfileID:ProfileDescriptor]();let familySet=Set(cat.families.map(\.id));guard familySet.count==cat.families.count else { throw CompositionError(.registry,"duplicateFamily") }
        let registry=SchemaRegistry(docs:docs)
        try registry.audit()
        for p in cat.profiles {
            let suffix=String(p.id.rawValue.dropFirst("composition.".count))
            guard byID[p.id]==nil, familySet.contains(p.familyID),p.modelID=="composition",p.status=="design-profile-not-admitted",p.inputSchema==SchemaRegistry.base+"inputs#/$defs/"+suffix,p.parametersSchema==SchemaRegistry.base+"parameters#/$defs/"+suffix,p.instanceSchema==SchemaRegistry.base+"request#/$defs/"+suffix else { throw CompositionError(.registry,"profileIdentity") }
            for ref in [p.inputSchema,p.parametersSchema,p.instanceSchema] { _ = try registry.resolve(ref,document:SchemaRegistry.base+"request") }
            byID[p.id]=p
        }
        guard Set(byID.keys)==Set(ProfileID.allCases), Set(cat.profiles.map(\.familyID))==familySet else { throw CompositionError(.registry,"profileCoverage") }
        return Self(version:cat.version,profiles:cat.profiles,families:cat.families,byID:byID,schema:registry)
    }
    /// The descriptor of a profile.
    public func descriptor(for id:ProfileID) -> ProfileDescriptor? { byID[id] }
    /// The profiles of one family, in catalogue order.
    public func profiles(inFamily id:String) -> [ProfileDescriptor] { profiles.filter{$0.familyID==id} }
    /// The profiles of one kind, in catalogue order.
    public func profiles(ofKind kind:ProfileKind) -> [ProfileDescriptor] { profiles.filter{$0.kind==kind} }
    /// Checks `value` against the input schema of `id`; throws the first violation with its JSON pointer.
    public func validateInput(_ value:JSONValue,for id:ProfileID) throws {
        guard let p=byID[id] else { throw CompositionError(.registry,"unknownProfile") };_ = try CompositionJSON.encode(value);try schema.validate(value,ref:p.inputSchema,path:"/input")
    }
    /// Checks `value` against the parameters schema of `id`; throws the first violation with its JSON pointer.
    public func validateParameters(_ value:JSONValue,for id:ProfileID) throws {
        guard let p=byID[id] else { throw CompositionError(.registry,"unknownProfile") };_ = try CompositionJSON.encode(value);try schema.validate(value,ref:p.parametersSchema,path:"/parameters")
    }
    /// Effective top-level defaults only. Does not mutate declarations or bind style resources.
    public func effectiveParameters(_ request:CompositionRequest) throws -> JSONValue {
        let authored=request.instance.declaration.parametersWire;try validateParameters(authored,for:request.profile)
        guard let p=byID[request.profile],var object=authored.object else { throw CompositionError(.registry,"parameters") }
        let (s,doc)=try schema.resolve(p.parametersSchema,document:SchemaRegistry.base+"parameters")
        for (key,rule) in s["properties"]?.object ?? [:] where object[key]==nil {
            var rule=rule;if let r=rule["$ref"]?.string { rule=try schema.resolve(r,document:doc).0 };if let v=rule["default"] { object[key]=v }
        };return .object(object)
    }
    fileprivate func validateRoot(_ v:JSONValue) throws { try schema.validate(v,ref:SchemaRegistry.base+"request",path:"") }
}

private struct SchemaRegistry: Sendable {
    static let base="urn:swift-composition-graphics:r0:"
    let docs:[String:JSONValue]
    func resolve(_ ref:String,document:String) throws -> (JSONValue,String) {
        let parts=ref.split(separator:"#",maxSplits:1,omittingEmptySubsequences:false);let id=parts[0].isEmpty ? document:String(parts[0])
        guard var x=docs[id] else { throw CompositionError(.registry,"unresolvedRef") }
        if parts.count==2 && !parts[1].isEmpty {
            guard parts[1].hasPrefix("/") else { throw CompositionError(.registry,"refFragment") }
            for k in parts[1].dropFirst().split(separator:"/",omittingEmptySubsequences:false) {
                let key=String(k).replacingOccurrences(of:"~1",with:"/").replacingOccurrences(of:"~0",with:"~");guard let v=x[key] else { throw CompositionError(.registry,"refFragment") };x=v
            }
        };return (x,id)
    }
    func audit() throws {
        let known:Set<String>=["$schema","$id","title","$defs","$ref","description","examples","default","type","properties","required","additionalProperties","propertyNames","maxProperties","enum","const","minLength","maxLength","pattern","minimum","maximum","exclusiveMinimum","items","minItems","maxItems","oneOf","allOf","if","then"]
        func visit(_ rule:JSONValue,_ doc:String) throws {
            if rule.bool != nil { return };guard let s=rule.object else { throw CompositionError(.registry,"schemaShape") }
            guard Set(s.keys).isSubset(of:known) else { throw CompositionError(.registry,"unsupportedSchemaKeyword") }
            if let p=s["pattern"]?.string,!Self.patterns.contains(p) { throw CompositionError(.registry,"unsupportedPattern") }
            if let r=s["$ref"]?.string { _=try resolve(r,document:doc) }
            for k in ["$defs","properties"] { for v in (s[k]?.object ?? [:]).values { try visit(v,doc) } }
            for k in ["allOf","oneOf"] { for v in s[k]?.array ?? [] { try visit(v,doc) } }
            for k in ["additionalProperties","propertyNames","items","if","then"] { if let v=s[k] { try visit(v,doc) } }
        }
        for (id,s) in docs { try visit(s,id) }
    }
    static let patterns:Set<String>=["^[A-Za-z][A-Za-z0-9._-]{0,127}$","^[A-Za-z]{2,8}(-[A-Za-z0-9]{1,8})*$","^[A-Z]{3}$"]
    static func matches(_ s:String,_ p:String) -> Bool {
        let b=Array(s.utf8);func alpha(_ c:UInt8)->Bool{(65...90).contains(c)||(97...122).contains(c)};func digit(_ c:UInt8)->Bool{(48...57).contains(c)}
        switch p {
        case "^[A-Za-z][A-Za-z0-9._-]{0,127}$":return (1...128).contains(b.count) && alpha(b[0]) && b.dropFirst().allSatisfy{alpha($0)||digit($0)||[46,95,45].contains($0)}
        case "^[A-Z]{3}$":return b.count==3 && b.allSatisfy{(65...90).contains($0)}
        case "^[A-Za-z]{2,8}(-[A-Za-z0-9]{1,8})*$":let parts=b.split(separator:45,omittingEmptySubsequences:false);guard let first=parts.first,(2...8).contains(first.count),first.allSatisfy(alpha) else { return false };return parts.dropFirst().allSatisfy{(1...8).contains($0.count)&&$0.allSatisfy{alpha($0)||digit($0)}}
        default:return false
        }
    }
    func validate(_ v:JSONValue,ref:String,path:String) throws {
        let (s,d)=try resolve(ref,document:Self.base+"request");var work=0;try check(v,s,d,path,0,&work)
    }
    private func check(_ v:JSONValue,_ rule:JSONValue,_ doc:String,_ path:String,_ depth:Int,_ work:inout Int) throws {
        work+=1;guard work<=1_000_000,depth<=256 else { throw CompositionError(.registry,"validationBudget",pointer:path) }
        func failure(_ code:String,_ at:String?=nil)->CompositionError{.init(.schema,code,pointer:at ?? path)}
        if let b=rule.bool { if !b { throw failure("falseSchema") };return }
        guard let s=rule.object else { throw CompositionError(.registry,"schemaShape") }
        if let ref=s["$ref"]?.string { let (next,d)=try resolve(ref,document:doc);try check(v,next,d,path,depth+1,&work) }
        func typeMatches(_ t:String)->Bool { switch t { case "object":v.object != nil;case "array":v.array != nil;case "number":v.number != nil;case "integer":v.number?.isInteger==true;case "boolean":v.bool != nil;case "string":v.string != nil;case "null":v == .null;default:false } }
        if let t=s["type"]?.string,!typeMatches(t){throw failure("type."+t)}
        if let t=s["type"]?.array,!t.compactMap(\.string).contains(where:typeMatches){throw failure("type.union")}
        if let c=s["const"],v != c { throw failure("const") };if let e=s["enum"]?.array,!e.contains(v){throw failure("enum")}
        func size(_ key:String)->Int?{s[key]?.number?.intValue}
        if let str=v.string {
            let n=str.unicodeScalars.count;if let m=size("minLength"),n<m{throw failure("minLength")};if let m=size("maxLength"),n>m{throw failure("maxLength")};if let p=s["pattern"]?.string,!Self.matches(str,p){throw failure("pattern")}
        }
        if let n=v.number { if let x=s["minimum"]?.number,n<x { throw failure("minimum") };if let x=s["maximum"]?.number,n>x{throw failure("maximum")};if let x=s["exclusiveMinimum"]?.number,n<=x{throw failure("exclusiveMinimum")} }
        if let a=v.array { if let m=size("minItems"),a.count<m{throw failure("minItems")};if let m=size("maxItems"),a.count>m{throw failure("maxItems")};if let item=s["items"] { for (i,x) in a.enumerated(){try check(x,item,doc,pointer(path,String(i)),depth+1,&work)} } }
        if let o=v.object {
            if let m=size("maxProperties"),o.count>m{throw failure("maxProperties")}
            for k in s["required"]?.array?.compactMap(\.string) ?? [] where o[k]==nil { throw failure("required",pointer(path,k)) }
            for k in o.keys.sorted() { guard let x=o[k] else {continue};let kp=pointer(path,k)
                if let names=s["propertyNames"] { try check(.string(k),names,doc,kp,depth+1,&work) }
                if let p=s["properties"]?[k] { try check(x,p,doc,kp,depth+1,&work) }
                else if let additional=s["additionalProperties"] { if additional.bool==false{throw failure("unknownField",kp)};try check(x,additional,doc,kp,depth+1,&work) }
            }
        }
        for r in s["allOf"]?.array ?? [] { try check(v,r,doc,path,depth+1,&work) }
        if let choices=s["oneOf"]?.array {
            var matches=0;var first:CompositionError?
            for choice in choices { do { try check(v,choice,doc,path,depth+1,&work);matches+=1 } catch let e as CompositionError where e.stage == .schema { if first==nil{first=e} } }
            if matches != 1 { throw first ?? failure("oneOf") }
        }
        if let condition=s["if"] {
            var matched=true;do { try check(v,condition,doc,path,depth+1,&work) } catch let e as CompositionError where e.stage == .schema { matched=false }
            if matched,let thenRule=s["then"] { try check(v,thenRule,doc,path,depth+1,&work) }
        }
    }
}

/// What a bound asset is.
public enum AssetKind:String,Codable,Sendable {
    /// A raster image.
    case image
    /// A static vector graphic.
    case graphic
}

/// The caller's statement that an asset ID exists and is of a kind.
public struct AssetBinding:Equatable,Sendable {
    /// The asset ID that requests name.
    public let id:String
    /// The kind the asset is bound as.
    public let kind:AssetKind
    /// Binds `id` as `kind`.
    public init(id:String,kind:AssetKind){self.id=id;self.kind=kind}
}
/// Caller supplies identity/kind only; content bytes, hashes, codecs and geometry are future resolver gates.
public struct AssetBindings:Sendable {
    private let byID:[String:AssetKind]
    /// The bindings; IDs must be unique and match `^[A-Za-z][A-Za-z0-9._-]{0,127}$`.
    public init(_ bindings:[AssetBinding] = []) throws {
        var x=[String:AssetKind]();for b in bindings { guard SchemaRegistry.matches(b.id,"^[A-Za-z][A-Za-z0-9._-]{0,127}$"),x[b.id]==nil else { throw CompositionError(.semantic,"asset.bindingIdentity") };x[b.id]=b.kind };byID=x
    }
    /// The kind `id` is bound as, or nil when it is not bound.
    public func kind(for id:String)->AssetKind?{byID[id]}
    /// The bindings, sorted by ID.
    public var all:[AssetBinding]{byID.sorted{$0.key<$1.key}.map{AssetBinding(id:$0.key,kind:$0.value)}}
}

/// Validated native value. Only CompositionCodec manufactures this wrapper.
public struct ValidatedComposition:Sendable,Equatable {
    /// The admitted request.
    public let request:CompositionRequest
    fileprivate init(_ request:CompositionRequest){self.request=request}
}

/// The admission boundary: strict JSON, schema validation, semantic checks and asset bindings.
///
/// ```swift
/// let codec = CompositionCodec(registry: try .bundled(), bindings: try AssetBindings())
/// let validated = try codec.decode(data)          // ValidatedComposition
/// let bytes = try codec.encode(validated)         // canonical JSON
/// ```
public struct CompositionCodec:Sendable {
    /// The profile registry requests are checked against.
    public let registry:ProfileRegistry
    /// The assets requests may name.
    public let bindings:AssetBindings
    /// Size, depth and item budgets for JSON.
    public let limits:JSONLimits
    /// A codec over `registry` and `bindings`.
    public init(registry:ProfileRegistry,bindings:AssetBindings,limits:JSONLimits = .r0){self.registry=registry;self.bindings=bindings;self.limits=limits}
    /// Decodes and admits request JSON; throws a ``CompositionError`` with stage, code and pointer.
    public func decode(_ data:Data)throws->ValidatedComposition { try admitWire(CompositionJSON.decode(data,limits:limits)) }
    /// Admits a natively built request.
    public func validate(_ request:CompositionRequest)throws->ValidatedComposition { let v=request.wireValue;_ = try CompositionJSON.encode(v,limits:limits);return try admitWire(v) }
    private func admitWire(_ v:JSONValue)throws->ValidatedComposition {
        try registry.validateRoot(v);try SemanticValidator(registry:registry,bindings:bindings).validate(v);return ValidatedComposition(try CompositionRequest(wire:v))
    }
    /// Canonical JSON of an admitted request, checked again on the way out.
    public func encode(_ validated:ValidatedComposition)throws->Data { let v=try validate(validated.request);return try CompositionJSON.encode(v.request.wireValue,limits:limits) }
}
