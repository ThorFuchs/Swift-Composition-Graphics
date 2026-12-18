import Foundation

/// Value-level bridge. The strict public admission boundary is CompositionCodec;
/// ordinary Codable is for trusted inputs, not duplicate-key or precision admission.
public protocol CompositionWireValue: Codable, Equatable, Sendable {
    init(wire: JSONValue) throws
    var wireValue: JSONValue { get }
}
public extension CompositionWireValue {
    init(from decoder: any Decoder) throws { try self.init(wire: JSONValue(from: decoder)) }
    func encode(to encoder: any Encoder) throws { try wireValue.encode(to: encoder) }
}
extension JSONValue: CompositionWireValue { public init(wire: JSONValue) { self=wire }; public var wireValue:JSONValue { self } }
extension JSONNumber: CompositionWireValue {
    public init(wire:JSONValue) throws { guard let n=wire.number else { throw CompositionError(.schema,"type.number") };self=n }
    public var wireValue:JSONValue { .number(self) }
}
extension String: CompositionWireValue { public init(wire:JSONValue) throws { guard let x=wire.string else { throw CompositionError(.schema,"type.string") };self=x };public var wireValue:JSONValue { .string(self) } }
extension Bool: CompositionWireValue { public init(wire:JSONValue) throws { guard let x=wire.bool else { throw CompositionError(.schema,"type.boolean") };self=x };public var wireValue:JSONValue { .bool(self) } }
extension Int: CompositionWireValue { public init(wire:JSONValue) throws { guard let x=wire.number?.intValue else { throw CompositionError(.schema,"type.integer") };self=x };public var wireValue:JSONValue { .number(JSONNumber(self)) } }
extension Array: CompositionWireValue where Element:CompositionWireValue {
    public init(wire:JSONValue) throws { guard let a=wire.array else { throw CompositionError(.schema,"type.array") };self=try a.map { try Element(wire:$0) } }
    public var wireValue:JSONValue { .array(map(\.wireValue)) }
}
extension Dictionary: CompositionWireValue where Key == String, Value:CompositionWireValue {
    public init(wire:JSONValue) throws { guard let o=wire.object else { throw CompositionError(.schema,"type.object") };self=try o.mapValues { try Value(wire:$0) } }
    public var wireValue:JSONValue { .object(mapValues(\.wireValue)) }
}
public protocol WireStringEnum: CompositionWireValue, RawRepresentable where RawValue == String {}
public extension WireStringEnum {
    init(wire: JSONValue) throws { guard let s=wire.string,let v=Self(rawValue:s) else { throw CompositionError(.schema,"enum") };self=v }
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
    public let declaration: ProfileDeclaration
    public let style: CompositionStyle?
    public var profile: ProfileID { declaration.profile }
    public init(declaration:ProfileDeclaration,style:CompositionStyle?=nil) { self.declaration=declaration;self.style=style }
    public init(wire:JSONValue) throws {
        let o=try wireObject(wire,["profile","input","parameters","style"])
        declaration=try ProfileDeclaration(profile:wireRead(o,"profile",ProfileID.self),input:wireRead(o,"input",JSONValue.self),parameters:wireRead(o,"parameters",JSONValue.self))
        style=try wireOptional(o,"style",CompositionStyle.self)
    }
    public var wireValue:JSONValue {
        var o:[String:JSONValue]=["profile":profile.wireValue,"input":declaration.inputWire,"parameters":declaration.parametersWire];if let style { o["style"]=style.wireValue };return .object(o)
    }
}
public struct CompositionRequest: CompositionWireValue {
    public let instance:CompositionInstance
    public let frame:CompositionFrame
    public var profile:ProfileID { instance.profile }
    public var schemaVersion:Int { 1 }
    public init(instance:CompositionInstance,frame:CompositionFrame) { self.instance=instance;self.frame=frame }
    public init(wire:JSONValue) throws {
        var o=try wireObject(wire,["schemaVersion","profile","input","parameters","frame","style"])
        guard try wireRead(o,"schemaVersion",Int.self)==1 else { throw CompositionError(.schema,"schemaVersion",pointer:"/schemaVersion") }
        frame=try wireRead(o,"frame",CompositionFrame.self);o.removeValue(forKey:"frame");o.removeValue(forKey:"schemaVersion");instance=try CompositionInstance(wire:.object(o))
    }
    public var wireValue:JSONValue {
        var o=instance.wireValue.object ?? [:];o["schemaVersion"] = .number(JSONNumber(1));o["frame"]=frame.wireValue;return .object(o)
    }
}
