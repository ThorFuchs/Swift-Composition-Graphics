import Foundation
import XCTest
@testable import CompositionCore

final class CompositionCoreTests: XCTestCase {
    private func fixture(_ name:String)throws->Data {
        guard let url=Bundle.module.url(forResource:"Fixtures",withExtension:nil)?.appendingPathComponent(name+".json") else { throw CompositionError(.registry,"missingFixture") };return try Data(contentsOf:url)
    }
    private func context()throws->(CompositionCodec,[JSONValue]) {
        let registry=try ProfileRegistry.bundled(),f=try CompositionJSON.decode(fixture("specimens"))
        let bindings=try AssetBindings((f["assetBindings"]?.array ?? []).map{b in guard let id=b["assetID"]?.string,let k=b["kind"]?.string,let kind=AssetKind(rawValue:k) else { throw CompositionError(.registry,"fixtureAsset") };return AssetBinding(id:id,kind:kind)})
        return (CompositionCodec(registry:registry,bindings:bindings),f["specimens"]?.array ?? [])
    }
    func testAllSpecimensAndNativeRoundTrip()throws {
        let (codec,specimens)=try context();XCTAssertEqual(codec.registry.profiles.count,29);XCTAssertEqual(codec.registry.families.count,11);XCTAssertEqual(codec.registry.profiles(ofKind:.component).count,14);XCTAssertEqual(codec.registry.profiles(ofKind:.composite).count,14);XCTAssertEqual(codec.registry.profiles(ofKind:.freeform).count,1);XCTAssertEqual(specimens.count,87)
        var profiles=Set<ProfileID>();var tiers=Set<String>();var n=0
        for s in specimens {
            let id=try XCTUnwrap(s["id"]?.string),req=try XCTUnwrap(s["request"]),v=try codec.decode(CompositionJSON.encode(req));profiles.insert(v.request.profile);tiers.insert(id)
            XCTAssertEqual(v.request.wireValue,req,id);let bytes=try codec.encode(v);XCTAssertEqual(bytes,try CompositionJSON.encode(req),id);XCTAssertEqual(try codec.decode(bytes),v,id)
            try codec.registry.validateInput(v.request.instance.declaration.inputWire,for:v.request.profile)
            try codec.registry.validateParameters(v.request.instance.declaration.parametersWire,for:v.request.profile)
            _=try codec.registry.effectiveParameters(v.request);n+=1
        }
        XCTAssertEqual(profiles,Set(ProfileID.allCases));XCTAssertEqual(tiers.count,87);print("CP01_SPECIMENS_PASS profiles=\(profiles.count) specimens=\(n) typedRoundTrips=\(n)")
    }
    func testAllR0NegativeWitnesses()throws {
        let (codec,_)=try context(),cases=try XCTUnwrap(CompositionJSON.decode(fixture("negative")).array);XCTAssertEqual(cases.count,29)
        for c in cases {
            let id=try XCTUnwrap(c["id"]?.string),stage=try XCTUnwrap(c["stage"]?.string)
            let bytes:Data;if let raw=c["raw"]?.string{bytes=Data(raw.utf8)}else{bytes=try CompositionJSON.encode(XCTUnwrap(c["request"]))}
            do { _=try codec.decode(bytes);XCTFail("negative admitted: \(id)") } catch let e as CompositionError { XCTAssertEqual(e.stage.rawValue,stage,"\(id) \(e)") } catch { XCTFail("\(id) unexpected \(error)") }
        };print("CP01_R0_NEGATIVES_PASS cases=\(cases.count)")
    }
    func testClosedFieldsForEveryProfile()throws {
        let(codec,specimens)=try context();var count=0
        for s in specimens {
            let r=try XCTUnwrap(s["request"]?.object)
            for k in ["input","parameters"] { var x=r;var y=try XCTUnwrap(x[k]?.object);y["unknownExtension"] = .bool(true);x[k] = .object(y);XCTAssertThrowsError(try codec.decode(CompositionJSON.encode(.object(x)))) { e in XCTAssertEqual((e as? CompositionError)?.stage,.schema) };count+=1 }
        };print("CP01_CLOSED_FIELDS_PASS cases=\(count)")
    }
    func testExactNumbersAndParserBoundaries()throws {
        let data=Data(#"{"exact":9007199254740993,"decimal":0.10000000000000001,"exp":1e2,"zero":-0,"escaped":"\uD83D\uDE00","nil":null}"#.utf8)
        let x=try CompositionJSON.decode(data);XCTAssertEqual(x["exact"]?.number?.lexeme,"9007199254740993");XCTAssertEqual(x["decimal"]?.number?.lexeme,"0.10000000000000001");XCTAssertEqual(x["escaped"]?.string,"😀");XCTAssertEqual(x["nil"],.null);XCTAssertNil(x["absent"]);XCTAssertEqual(try CompositionJSON.decode(CompositionJSON.encode(x)),x)
        XCTAssertGreaterThan(try JSONNumber(lexeme:"9007199254740993"),try JSONNumber(lexeme:"9007199254740992"));XCTAssertEqual(try JSONNumber(lexeme:"1e2"),JSONNumber(100))
        let malformed=["{\"a\":0,\"\\u0061\":1}","[1,]","01","1.","1e","+1","NaN","1e999","1e-999","true false","\"\\uD800\"","\"\\uDC00\"","\"\\uD800\\u0041\"","\"\u{0001}\"","{\"a\":1,}"]
        for s in malformed { XCTAssertThrowsError(try CompositionJSON.decode(Data(s.utf8)),s) }
        XCTAssertThrowsError(try CompositionJSON.decode(Data([34,255,34])))
        XCTAssertThrowsError(try CompositionJSON.decode(Data("[1,2]".utf8),limits:.init(maxBytes:3)))
        XCTAssertThrowsError(try CompositionJSON.decode(Data("[[[0]]]".utf8),limits:.init(maxDepth:2)))
        XCTAssertThrowsError(try CompositionJSON.decode(Data("[1,2]".utf8),limits:.init(maxItems:2)))
        XCTAssertThrowsError(try CompositionJSON.encode(.array([.null,.null]),limits:.init(maxItems:2)))
        print("CP01_STRICT_JSON_PASS malformed=\(malformed.count+1) budget=4")
    }
    func testTypedConstructionAndDefaults()throws {
        let (codec,_)=try context()
        let authored=CompositionRequest(instance:.init(declaration:.scalarCard(input:.init(title:"Employees",value:JSONNumber(1280)),parameters:.init())),frame:.init(width:JSONNumber(240),height:JSONNumber(120),unit:.pt))
        let v=try codec.validate(authored);XCTAssertEqual(v.request,authored)
        XCTAssertEqual(try codec.registry.effectiveParameters(authored)["numberFormat"]?.string,"decimal");XCTAssertEqual(authored.instance.declaration.parametersWire,.object([:]))
        let trusted=try JSONDecoder().decode(CompositionRequest.self,from:JSONEncoder().encode(authored));XCTAssertEqual(trusted,authored)
        XCTAssertThrowsError(try JSONEncoder().encode(JSONNumber(lexeme:"0.10000000000000001")))
        XCTAssertThrowsError(try AssetBindings([.init(id:"same",kind:.image),.init(id:"same",kind:.graphic)]))
    }
}
