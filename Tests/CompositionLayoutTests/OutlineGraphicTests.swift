// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import DiagramKit
import Foundation
import Testing
@testable import CompositionTemplates

@Suite struct OutlineGraphicTests {
    private func document(_ form: String, _ items: [String], _ extra: String = "", width: Int = 680) -> String {
        #"{"schemaVersion": 1, "outline": {"form": "\#(form)", \#(extra.isEmpty ? "" : extra + ", ")"items": [\#(items.joined(separator: ", "))]}, "frame": {"width": \#(width), "height": 100, "unit": "pt"}}"#
    }
    private func titles(_ names: String...) -> [String] { names.map { #"{"title": "\#($0)"}"# } }
    private func full(_ count: Int) -> [String] { (1...count).map { #"{"title": "Title\#($0)", "text": "Words\#($0)"}"# } }
    private func grouped(_ names: String...) -> [String] { names.map { #"{"group": "\#($0)", "text": "of\#($0)"}"# } }
    private static let tree = [#"{"title": "Root"}"#, #"{"title": "Left", "parent": "Root"}"#, #"{"title": "Right", "parent": "Root"}"#,
                               #"{"title": "L1", "parent": "Left"}"#, #"{"title": "L2", "parent": "Left"}"#]

    private func drawing(_ source: String, options: CompositionDiagramOptions = CompositionDiagramOptions()) throws -> CompositionDrawing {
        try CompositionDiagramEngine.drawing(for: DiagramRequest(language: .composition, source: source), options: options)
    }
    private func message(_ source: String) -> String {
        do { _ = try drawing(source); return "accepted" } catch { return "\(error)" }
    }
    private func runs(_ drawing: CompositionDrawing) -> [SceneText] {
        func texts(_ items: [SceneItem]) -> [SceneText] {
            items.flatMap { item -> [SceneText] in
                switch item {
                case .text(let run): [run]
                case .group(let children, _, _), .labeled(let children, _): texts(children)
                default: []
                }
            }
        }
        return texts(drawing.scene.items)
    }
    private func places(_ drawing: CompositionDrawing) -> [String: Point] { Dictionary(runs(drawing).map { ($0.text, $0.origin) }) { first, _ in first } }

    // MARK: Forms

    @Test func levelsAndRingsReadFromTopToBottom() throws {
        for (form, extra) in [("pyramid", ""), ("pyramid", #""direction": "down""#), ("rings", ""), ("rings", #""layout": {"prefer": "rows"}"#)] {
            let drawing = try drawing(document(form, full(4), extra)), at = places(drawing)
            let y = try (1...4).map { try #require(at["Title\($0)"]).y }
            #expect(y == y.sorted() && Set(y).count == 4, "\(form) \(extra)")
            #expect(drawing.diagnostics.isEmpty && drawing.limitations.isEmpty)
        }
    }

    @Test func aPyramidOfNamesHoldsThemAndOneWithTextsLeavesThemBeside() throws {
        let inside = places(try drawing(document("pyramid", titles("One", "Two", "Three")))), beside = places(try drawing(document("pyramid", full(3))))
        #expect(try #require(inside["One"]).x > 250 && #require(inside["One"]).x < 340)
        #expect(Set(try (1...3).map { try #require(beside["Title\($0)"]).x }).count == 1)
        #expect(message(document("pyramid", full(3), #""layout": {"prefer": "inside"}"#)).contains("outline.layout.form at /outline/layout/prefer"))
    }

    @Test func fieldsKeepTheNamesOfTheirRowsAndColumns() throws {
        let items = grouped("A", "B", "C", "D"), names = #""columns": ["Good", "Bad"], "rows": ["In", "Out"]"#
        let wide = places(try drawing(document("fields", items, names)))
        let (a, b, c) = (try #require(wide["A"]), try #require(wide["B"]), try #require(wide["C"]))
        #expect(a.y == b.y && a.x < b.x && a.x == c.x && a.y < c.y)
        let narrow = try drawing(document("fields", items, names, width: 260)), words = runs(narrow).map(\.text)
        #expect(narrow.limitations == [.otherArrangement])
        #expect(["In, Good", "In, Bad", "Out, Good", "Out, Bad"].allSatisfy(words.contains), "\(words)")
    }

    @Test func aHubStandsBetweenItsPointsAndACycleIsNumbered() throws {
        let hub = places(try drawing(document("hub", full(4), #""center": "Hub""#)))
        let center = try #require(hub["Hub"])
        #expect(try #require(hub["Title1"]).y < center.y && #require(hub["Title3"]).y > center.y)
        #expect(try #require(hub["Title2"]).x > center.x && #require(hub["Title4"]).x < center.x)
        #expect(message(document("hub", full(4))).contains("required at /outline/center"))
        for width in [680, 300] {
            let words = runs(try drawing(document("cycle", full(5), #""locale": "de""#, width: width))).map { $0.text.replacingOccurrences(of: "\u{A0}", with: " ") }
            #expect((1...5).allSatisfy { words.contains("\($0)") } && words.contains("Dann wieder bei 1") == (width == 300))
        }
    }

    @Test(arguments: 3...10) func cardsAroundAHubNeverTouch(_ count: Int) throws {
        let long = (1...count).map { #"{"title": "Title\#($0)", "text": "\#(String(repeating: "word ", count: 4 + 5 * ($0 % 3)))"}"# }
        for (form, extra) in [("hub", #""center": "Middle""#), ("cycle", #""center": "Middle""#), ("cycle", "")] where form == "hub" || count <= 8 {
            let result = try drawing(document(form, long, extra))
            #expect(result.limitations.isEmpty && result.diagnostics.isEmpty && result.scene.size.width == 680, "\(form) \(extra)")
        }
    }

    @Test func parentsStandAboveTheMiddleOfTheirChildren() throws {
        for form in ["organization", "blocks"] {
            let result = try drawing(document(form, Self.tree)), at = places(result)
            let root = try #require(at["Root"]), left = try #require(at["Left"]), right = try #require(at["Right"]), first = try #require(at["L1"]), second = try #require(at["L2"])
            #expect(root.y < left.y && left.y == right.y && left.y < first.y && first.y == second.y)
            #expect(first.x < left.x && left.x < second.x && second.x < right.x)
            #expect(result.limitations.isEmpty)
        }
        let up = places(try drawing(document("blocks", Self.tree, #""direction": "up""#)))
        #expect(try #require(up["Root"]).y > #require(up["L1"]).y)
    }

    @Test func aWideOrganizationHangsAndANarrowOneIsAList() throws {
        let many = Self.tree + (3...9).map { #"{"title": "Employee \#($0)", "parent": "Right"}"# }
        let hanging = try drawing(document("organization", many)), list = try drawing(document("organization", many, width: 200))
        #expect(hanging.templateNotes.first?.contains("hanging") == true && list.templateNotes.first?.contains("rows") == true)
        for drawing in [hanging, list] { #expect(runs(drawing).filter { ["Root", "Left", "Right", "L1", "L2"].contains($0.text) }.count == 5) }
    }

    @Test func aPersonHasAPictureOrInitials() throws {
        let anna = #"{"title": "Anna Maria Berg", "role": "Head", "picture": "anna"}"#
        let without = try drawing(document("people", [anna]))
        #expect(without.limitations == [.assetPlaceholder] && runs(without).map(\.text).contains("AB"))
        var options = CompositionDiagramOptions()
        try options.assets.addGraphic("anna", svg: ##"<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><rect width="8" height="8" fill="#336699"/></svg>"##)
        let with = try drawing(document("people", [anna]), options: options)
        #expect(with.limitations.isEmpty && !runs(with).map(\.text).contains("AB"))
        #expect(!runs(try drawing(document("organization", titles("Anna Berg")))).map(\.text).contains("AB"))
    }

    @Test func milestonesStandInTheirOrder() throws {
        let items = (1...4).map { #"{"period": "Q\#($0)", "title": "Event\#($0)"}"# }
        let across = places(try drawing(document("milestones", items))), down = places(try drawing(document("milestones", items, width: 260)))
        let x = try (1...4).map { try #require(across["Event\($0)"]).x }, y = try (1...4).map { try #require(down["Event\($0)"]).y }
        #expect(x == x.sorted() && Set(x).count == 4 && y == y.sorted() && Set(y).count == 4)
        #expect(message(document("milestones", titles("A", "B"))).contains("required at /outline/items/0/period"))
    }

    @Test func fromFiveEventsOnTheTextsStandAboveAndBelowTheLine() throws {
        let items = (1...6).map { #"{"period": "Q\#($0)", "title": "Event\#($0)", "text": "What happens in this quarter"}"# }
        let turns = try drawing(document("milestones", items)), at = places(turns)
        let events = try (1...6).map { try #require(at["Event\($0)"]) }
        #expect(turns.limitations.isEmpty && events.map(\.x) == events.map(\.x).sorted())
        #expect(Set([0, 2, 4].map { events[$0].y }).count == 1 && Set([1, 3, 5].map { events[$0].y }).count == 1 && events[0].y < events[1].y)
        let level = places(try drawing(document("milestones", items, #""layout": {"prefer": "columns"}"#, width: 900)))
        #expect(Set(try (1...6).map { try #require(level["Event\($0)"]).y }).count == 1)
    }

    @Test func anAssistantStandsBesideTheLineAndNotOnALevel() throws {
        let staff = Self.tree + [#"{"title": "Office", "parent": "Root", "assistant": true}"#, #"{"title": "Law", "parent": "Root", "assistant": true}"#]
        let at = places(try drawing(document("organization", staff, #""levels": ["Top", "Middle", "Low"]"#)))
        let root = try #require(at["Root"]), office = try #require(at["Office"]), law = try #require(at["Law"]), left = try #require(at["Left"])
        #expect(root.y < office.y && office.y == law.y && office.y < left.y && office.x < root.x && root.x < law.x)
        #expect(try #require(at["Middle"]).x < #require(at["L1"]).x && #require(at["Top"]).y < #require(at["Middle"]).y)
        // Every arrangement shows the assistants and the names of the levels.
        for width in [680, 420, 240] {
            let many = staff + (3...8).map { #"{"title": "Employee \#($0)", "parent": "Right"}"# }
            let words = runs(try drawing(document("organization", many, #""levels": ["Top", "Middle", "Low"]"#, width: width))).map(\.text)
            #expect(["Office", "Law", "Top", "Middle", "Low"].allSatisfy(words.contains), "\(width): \(words)")
        }
        // Three assistants of somebody without reports still have room.
        #expect(try drawing(document("organization", [Self.tree[0]] + staff.suffix(2) + [#"{"title": "Press", "parent": "Root", "assistant": true}"#])).limitations.isEmpty)
    }

    @Test func aQuoteHasTheMarksOfItsLanguageAndItsSpeakerBelow() throws {
        for (locale, marks) in [("en", "“Words1”"), ("de", "„Words1“"), ("fr", "«\u{A0}Words1\u{A0}»")] {
            let at = places(try drawing(document("quotes", full(3), #""locale": "\#(locale)""#)))
            #expect(try #require(at[marks]).y < #require(at["Title1"]).y, "\(at.keys)")
        }
        #expect(message(document("quotes", titles("A", "B"))).contains("required at /outline/items/0/text"))
    }

    @Test func theSubjectOfFourFieldsStandsWhereTheyMeet() throws {
        let items = grouped("A", "B", "C", "D")
        for (extra, width) in [("", 680), (#", "columns": ["Good", "Bad"], "rows": ["In", "Out"]"#, 680)] {
            let at = places(try drawing(document("fields", items, #""center": "Subject""# + extra, width: width)))
            let subject = try #require(at["Subject"]), first = try #require(at["ofA"]), last = try #require(at["D"])
            #expect(first.y < subject.y && subject.y < last.y && first.x < subject.x && subject.x < last.x)
        }
        #expect(runs(try drawing(document("fields", items, #""center": "Subject""#, width: 240))).map(\.text).contains("Subject"))
    }

    @Test func aHeadingInABarStandsAboveItsPointsAtEveryWidth() throws {
        for (form, names) in [("fields", ["A", "B", "C", "D"]), ("groups", ["A", "B", "C"]), ("sides", ["A", "B"])] {
            let items = names.map { #"{"group": "\#($0)", "text": "of\#($0)"}"# }
            for (width, extra) in [(680, ""), (240, ""), (680, #", "layout": {"prefer": "rows"}"#)] + (form == "fields" ? [(680, #", "center": "Subject""#)] : []) {
                let at = places(try drawing(document(form, items, #""headings": "bar""# + extra, width: width)))
                for name in names {
                    let heading = try #require(at[name]), point = try #require(at["of" + name])
                    #expect(heading.y < point.y || (heading.y == point.y && heading.x < point.x), "\(form) \(width) \(name)")
                }
            }
        }
        for form in ["hub", "cycle"] {
            for width in [680, 300] {
                let result = try drawing(document(form, full(5), #""center": "Middle", "headings": "bar""#, width: width)), at = places(result)
                for index in 1...5 { #expect(try #require(at["Title\(index)"]).y < #require(at["Words\(index)"]).y, "\(form) \(width)") }
                #expect(result.diagnostics.isEmpty && (width == 300) != result.limitations.isEmpty)
            }
        }
        #expect(message(document("groups", grouped("A", "B"), #""headings": "big""#)).contains("outline.headings at /outline/headings"))
    }

    @Test func iconsStandAboveTheWordsOrBesideThem() throws {
        let items = full(4), marked = items.map { $0.replacingOccurrences(of: "}", with: #", "icon": "star"}"#) }
        for (width, extra) in [(680, 20.0), (300, 0)] {
            let plain = try drawing(document("hub", items, #""center": "Hub""#, width: width)), icons = try drawing(document("hub", marked, #""center": "Hub""#, width: width))
            #expect(icons.diagnostics.isEmpty && icons.scene.size.height >= plain.scene.size.height + extra)
        }
        let unknown = try drawing(document("hub", marked.map { $0.replacingOccurrences(of: "star", with: "no-such-sign") }, #""center": "Hub""#))
        #expect(!unknown.diagnostics.isEmpty)
        #expect(message(document("rings", marked)).contains("unknownField at /outline/items/0/icon"))
    }

    @Test func aMatrixKeepsItsPlacesAndGroupsByThingInRows() throws {
        let items = [("A", "One", "a1"), ("B", "One", "b1"), ("B", "Two", "b2"), ("B", "Two", "b3")].map { #"{"column": "\#($0.0)", "row": "\#($0.1)", "text": "\#($0.2)"}"# }
        let wide = places(try drawing(document("matrix", items, #""highlight": "B""#))), narrow = try drawing(document("matrix", items, width: 220))
        let first = try #require(wide["a1"]), beside = try #require(wide["b1"]), below = try #require(wide["b2"]), again = try #require(wide["b3"])
        #expect(first.y == beside.y && first.x < beside.x && beside.y < below.y && below.y < again.y && below.x == again.x)
        // Below each other, a thing has only the aspects that something is said about.
        #expect(narrow.limitations == [.otherArrangement] && runs(narrow).map(\.text).filter { $0 == "Two" }.count == 1)
        #expect(message(document("matrix", items, #""highlight": "C""#)).contains("outline.highlight.unknown at /outline/highlight"))
        #expect(message(document("matrix", [#"{"column": "A", "text": "a"}"#, #"{"column": "A", "row": "One", "text": "a"}"#])).contains("required at /outline/items/0/row"))
        let many = (1...8).map { #"{"column": "C\#($0)", "row": "One", "text": "a"}"# }
        #expect(message(document("matrix", many)).contains("outline.columns.count at /outline/items"))
    }

    @Test func shiftsReadFromBeforeToAfter() throws {
        let items = [#"{"before": "Old", "after": "New"}"#]
        let wide = places(try drawing(document("shifts", items, #""locale": "de""#))), narrow = places(try drawing(document("shifts", items, #""columns": ["Today", "Soon"]"#, width: 260)))
        #expect(try #require(wide["Old"]).x < #require(wide["New"]).x && wide["Von"] != nil && wide["Zu"] != nil)
        #expect(try #require(narrow["Old"]).y < #require(narrow["New"]).y && narrow["Today"] != nil && narrow["Soon"] != nil)
        #expect(message(document("shifts", [#"{"title": "A", "before": "Old"}"#])).contains("required at /outline/items/0/after"))
    }

    @Test func plansStandInTheirPeriodsAndNeverOnEachOther() throws {
        let periods = #""periods": ["Q1", "Q2", "Q3"]"#
        func plan(_ title: String, _ lane: String, _ start: String, _ more: String = "") -> String { #"{"title": "\#(title)", "group": "\#(lane)", "start": "\#(start)"\#(more)}"# }
        let items = [plan("Late", "Lane", "Q3"), plan("Long", "Lane", "Q1", #", "end": "Q2""#), plan("Event", "Lane", "Q2", #", "milestone": true"#), plan("Other", "Second", "Q2")]
        let result = try drawing(document("roadmap", items, periods)), at = places(result)
        let late = try #require(at["Late"]), long = try #require(at["Long"]), event = try #require(at["Event"]), other = try #require(at["Other"])
        #expect(result.limitations.isEmpty && long.y == late.y && long.x < late.x && event.y > long.y && other.y > event.y)
        #expect(other.x > long.x && other.x < late.x)
        let rows = places(try drawing(document("roadmap", items, periods, width: 220)))
        #expect(rows["Q1\u{A0}–\u{A0}Q2"] != nil || rows["Q1 – Q2"] != nil)
        #expect(message(document("roadmap", items)).contains("required at /outline/periods"))
        #expect(message(document("roadmap", [plan("A", "L", "Q4")], periods)).contains("outline.period.unknown at /outline/items/0/start"))
        #expect(message(document("roadmap", [plan("A", "L", "Q2", #", "end": "Q1""#)], periods)).contains("outline.period.order at /outline/items/0/end"))
        #expect(message(document("roadmap", [plan("A", "L", "Q1", #", "end": "Q2", "milestone": true"#)], periods)).contains("outline.milestone.end at /outline/items/0/end"))
        #expect(message(document("roadmap", [plan("A", "L", "Q1")], #""periods": ["Q1", "Q1"]"#)).contains("outline.periods.duplicate at /outline/periods"))
    }

    // MARK: Room

    @Test(arguments: OutlineGraphic.Form.allCases) func everyWordIsDrawnAtEveryWidth(_ form: OutlineGraphic.Form) throws {
        let long = "Datenschutzbeauftragte prüfen jede neue Anwendung, bevor sie freigegeben wird"
        let items = (1...4).map { index -> String in
            var fields = [#""title": "Umweltverträglichkeit \#(index)""#]
            if form.itemKeys.contains("text") { fields.append(#""text": "\#(long)""#) }
            if form.itemKeys.contains("role") { fields.append(#""role": "Qualitätssicherung""#) }
            if form.groupCounts != nil { fields.append(#""group": "Gruppe \#(form == .sides ? index % 2 : index)""#) }
            if form.itemKeys.contains("parent"), index > 1 { fields.append(#""parent": "Umweltverträglichkeit \#(index == 4 ? 2 : 1)""#) }
            if form == .matrix { fields = [#""row": "Umweltverträglichkeit \#(index)""#, #""column": "Gruppe""#, #""text": "\#(long)""#] }
            if form == .shifts { fields += [#""before": "\#(long)""#, #""after": "Freigabe""#] }
            if form == .roadmap { fields += [#""start": "Q\#(index)""#] }
            if form == .milestones { fields.append(#""period": "Dezember 2026""#) }
            return "{" + fields.joined(separator: ", ") + "}"
        }
        let extra = form == .hub ? #""center": "Genehmigung""# : form == .roadmap ? #""periods": ["Q1", "Q2", "Q3", "Q4"]"# : ""
        for width in [240, 340, 480, 680, 1200] {
            let result = try drawing(document(form.rawValue, items, extra, width: width)), words = runs(result)
            let text = words.map(\.text).joined(separator: " ").replacingOccurrences(of: "\u{A0}", with: " ")
            #expect(text.components(separatedBy: "Umweltverträglichkeit").count == 5, "\(width): \(text)")
            #expect(!form.itemKeys.contains("text") || text.components(separatedBy: "Datenschutzbeauftragte").count == 5, "\(width): \(text)")
            #expect(!text.contains("…") && result.diagnostics.isEmpty && result.scene.size.width == Double(width))
            #expect(words.allSatisfy { $0.font.size >= 12 && $0.origin.x >= 0 && $0.origin.x < Double(width) && $0.origin.y <= result.scene.size.height })
        }
    }

    @Test func aWordWiderThanTheFrameIsAnError() {
        #expect(message(document("groups", grouped("Rechtsschutzversicherungsgesellschaften", "B"), width: 120)).contains("outline.fit at /frame"))
    }

    // MARK: Errors

    @Test func wrongOutlinesAreRefusedWithTheirPlace() {
        #expect(message(document("star", full(3))).contains("outline.form at /outline/form"))
        #expect(message(document("rings", full(6))).contains("outline.items.count at /outline/items"))
        #expect(message(document("fields", grouped("A", "B", "C"))).contains("outline.groups.count at /outline/items"))
        #expect(message(document("sides", full(2))).contains("required at /outline/items/0/group"))
        #expect(message(document("rings", [#"{"title": "A", "parent": "B"}"#, #"{"title": "B"}"#])).contains("unknownField at /outline/items/0/parent"))
        #expect(message(document("rings", full(3), #""arrows": "in""#)).contains("unknownField at /outline/arrows"))
        #expect(message(document("cycle", [#"{"id": "a"}"#] + full(3))).contains("required at /outline/items/0/title"))
        #expect(message(document("people", [#"{"text": "Words"}"#])).contains("required at /outline/items/0/title"))
        #expect(message(document("blocks", [#"{"title": "A", "parent": "C"}"#])).contains("outline.parent.unknown at /outline/items/0/parent"))
        #expect(message(document("blocks", [#"{"title": "A", "parent": "B"}"#, #"{"title": "B", "parent": "A"}"#])).contains("outline.parent.loop at /outline/items/0/parent"))
        #expect(message(document("blocks", titles("A", "A") + [#"{"title": "B", "parent": "A"}"#])).contains("outline.parent.ambiguous at /outline/items/2/parent"))
        #expect(message(document("organization", [#"{"title": "A", "assistant": true}"#])).contains("required at /outline/items/0/parent"))
        #expect(message(document("organization", titles("A") + [#"{"title": "B", "parent": "A", "assistant": 1}"#])).contains("outline.assistant at /outline/items/1/assistant"))
        #expect(message(document("organization", titles("A") + [#"{"title": "B", "parent": "A", "assistant": true}"#, #"{"title": "C", "parent": "B"}"#])).contains("outline.parent.assistant at /outline/items/2/parent"))
        #expect(message(document("organization", Self.tree, #""levels": ["Top"]"#)).contains("outline.levels.count at /outline/levels"))
        #expect(message(document("fields", grouped("A", "B", "C", "D"), #""rows": ["One"]"#)).contains("outline.names.count at /outline/rows"))
        #expect(message(document("hub", full(3), #""center": "A", "layout": {"prefer": "columns"}"#)).contains("outline.layout.form at /outline/layout/prefer"))
    }

    @Test func theExamplesShowEveryFormAsAsked() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Examples/Outline")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        var forms: Set<String> = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8), drawing = try drawing(source)
            #expect(drawing.limitations.isEmpty && drawing.diagnostics.isEmpty, "\(file.lastPathComponent)")
            if let form = try CompositionJSON.decode(Data(source.utf8)).object?["outline"]?.object?["form"]?.string { forms.insert(form) }
        }
        #expect(forms == Set(OutlineGraphic.Form.allCases.map(\.rawValue)))
    }
}
