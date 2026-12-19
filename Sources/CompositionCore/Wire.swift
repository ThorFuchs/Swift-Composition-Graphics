import Foundation

/// Value-level bridge. The strict public admission boundary is CompositionCodec;
/// ordinary Codable is for trusted inputs, not duplicate-key or precision admission.
public protocol CompositionWireValue: Codable, Equatable, Sendable {
    /// Reads the value from wire JSON, rejecting unknown fields and wrong types.
    init(wire: JSONValue) throws
    /// The value as wire JSON.
    var wireValue: JSONValue { get }
}
public extension CompositionWireValue {
    /// Decodes through ``JSONValue`` and ``init(wire:)``; for trusted input only.
    init(from decoder: any Decoder) throws { try self.init(wire: JSONValue(from: decoder)) }
    /// Encodes ``wireValue``.
    func encode(to encoder: any Encoder) throws { try wireValue.encode(to: encoder) }
}
extension JSONValue: CompositionWireValue {
    /// The wire value itself.
    public init(wire: JSONValue) { self=wire }
    /// The value itself.
    public var wireValue:JSONValue { self }
}
extension JSONNumber: CompositionWireValue {
    /// Reads the value from wire JSON; throws a schema error for the wrong type.
    public init(wire:JSONValue) throws { guard let n=wire.number else { throw CompositionError(.schema,"type.number") };self=n }
    /// The value as wire JSON.
    public var wireValue:JSONValue { .number(self) }
}
extension String: CompositionWireValue {
    /// Reads the value from wire JSON; throws a schema error for the wrong type.
    public init(wire:JSONValue) throws { guard let x=wire.string else { throw CompositionError(.schema,"type.string") };self=x }
    /// The value as wire JSON.
    public var wireValue:JSONValue { .string(self) }
}
extension Bool: CompositionWireValue {
    /// Reads the value from wire JSON; throws a schema error for the wrong type.
    public init(wire:JSONValue) throws { guard let x=wire.bool else { throw CompositionError(.schema,"type.boolean") };self=x }
    /// The value as wire JSON.
    public var wireValue:JSONValue { .bool(self) }
}
extension Int: CompositionWireValue {
    /// Reads the value from wire JSON; throws a schema error for the wrong type.
    public init(wire:JSONValue) throws { guard let x=wire.number?.intValue else { throw CompositionError(.schema,"type.integer") };self=x }
    /// The value as wire JSON.
    public var wireValue:JSONValue { .number(JSONNumber(self)) }
}
extension Array: CompositionWireValue where Element:CompositionWireValue {
    /// Reads the value from wire JSON; throws a schema error for the wrong type.
    public init(wire:JSONValue) throws { guard let a=wire.array else { throw CompositionError(.schema,"type.array") };self=try a.map { try Element(wire:$0) } }
    /// The value as wire JSON.
    public var wireValue:JSONValue { .array(map(\.wireValue)) }
}
extension Dictionary: CompositionWireValue where Key == String, Value:CompositionWireValue {
    /// Reads the value from wire JSON; throws a schema error for the wrong type.
    public init(wire:JSONValue) throws { guard let o=wire.object else { throw CompositionError(.schema,"type.object") };self=try o.mapValues { try Value(wire:$0) } }
    /// The value as wire JSON.
    public var wireValue:JSONValue { .object(mapValues(\.wireValue)) }
}
/// A string enumeration read from and written to wire JSON by its raw value.
public protocol WireStringEnum: CompositionWireValue, RawRepresentable where RawValue == String {}
public extension WireStringEnum {
    /// Reads the raw value; unknown strings are rejected.
    init(wire: JSONValue) throws { guard let s=wire.string,let v=Self(rawValue:s) else { throw CompositionError(.schema,"enum") };self=v }
    /// The raw value as a wire string.
    var wireValue:JSONValue { .string(rawValue) }
}
func wireObject(_ v:JSONValue,_ allowed:Set<String>) throws -> [String:JSONValue] {
    guard let o=v.object else { throw CompositionError(.schema,"type.object") }
    if let k=o.keys.sorted().first(where:{!allowed.contains($0)}) { throw CompositionError(.schema,"unknownField",pointer:pointer("",k)) };return o
}
func wireRead<T:CompositionWireValue>(_ o:[String:JSONValue],_ key:String,_ type:T.Type) throws -> T {
    guard let v=o[key] else { throw CompositionError(.schema,"required",pointer:pointer("",key)) };return try T(wire:v)
}
func wireOptional<T:CompositionWireValue>(_ o:[String:JSONValue],_ key:String,_ type:T.Type) throws -> T? { guard let v=o[key] else { return nil };return try T(wire:v) }

/// The profile discriminator and typed input/parameter pair cannot disagree.
public struct CompositionInstance: CompositionWireValue {
    /// The profile with its typed input and parameters.
    public let declaration: ProfileDeclaration
    /// Theme, variant and token overrides.
    public let style: CompositionStyle?
    /// The declared profile.
    public var profile: ProfileID { declaration.profile }
    /// An instance of `declaration` with an optional style.
    public init(declaration:ProfileDeclaration,style:CompositionStyle?=nil) { self.declaration=declaration;self.style=style }
    /// Reads the value from wire JSON; throws a schema error for the wrong shape.
    public init(wire:JSONValue) throws {
        let o=try wireObject(wire,["profile","input","parameters","style"])
        declaration=try ProfileDeclaration(profile:wireRead(o,"profile",ProfileID.self),input:wireRead(o,"input",JSONValue.self),parameters:wireRead(o,"parameters",JSONValue.self))
        style=try wireOptional(o,"style",CompositionStyle.self)
    }
    /// The value as wire JSON.
    public var wireValue:JSONValue {
        var o:[String:JSONValue]=["profile":profile.wireValue,"input":declaration.inputWire,"parameters":declaration.parametersWire];if let style { o["style"]=style.wireValue };return .object(o)
    }
}
/// A whole R0 request: an instance in a frame, at schema version 1.
///
/// ```json
/// { "schemaVersion": 1, "profile": "composition.scalar-card",
///   "input": { "title": "Employees", "value": 1280 }, "parameters": { "numberFormat": "integer" },
///   "frame": { "width": 320, "height": 200, "unit": "pt", "padding": 12 } }
/// ```
public struct CompositionRequest: CompositionWireValue {
    /// The profile, input, parameters and style.
    public let instance:CompositionInstance
    /// The drawing surface.
    public let frame:CompositionFrame
    /// The declared profile.
    public var profile:ProfileID { instance.profile }
    /// The schema version; always 1.
    public var schemaVersion:Int { 1 }
    /// A request of `instance` in `frame`.
    public init(instance:CompositionInstance,frame:CompositionFrame) { self.instance=instance;self.frame=frame }
    /// Reads the value from wire JSON; throws a schema error for the wrong shape.
    public init(wire:JSONValue) throws {
        var o=try wireObject(wire,["schemaVersion","profile","input","parameters","frame","style"])
        guard try wireRead(o,"schemaVersion",Int.self)==1 else { throw CompositionError(.schema,"schemaVersion",pointer:"/schemaVersion") }
        frame=try wireRead(o,"frame",CompositionFrame.self);o.removeValue(forKey:"frame");o.removeValue(forKey:"schemaVersion");instance=try CompositionInstance(wire:.object(o))
    }
    /// The value as wire JSON.
    public var wireValue:JSONValue {
        var o=instance.wireValue.object ?? [:];o["schemaVersion"] = .number(JSONNumber(1));o["frame"]=frame.wireValue;return .object(o)
    }
}
