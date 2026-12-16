/// Cross-field predicates from the R0 reference. All paths originate in schema-validated values.
/// No renderer/resource resolution or default-induced mutation occurs here.
struct SemanticValidator {
    let registry:ProfileRegistry,bindings:AssetBindings
    func validate(_ r:JSONValue)throws { try request(r,"",0) }
    private func req(_ ok:Bool,_ code:String,_ p:String)throws { if !ok{throw CompositionError(.semantic,code,pointer:p)} }
    private func field(_ v:JSONValue,_ k:String)throws->JSONValue { guard let x=v[k] else { throw CompositionError(.registry,"validatedFieldMissing",pointer:pointer("",k)) };return x }
    private func number(_ v:JSONValue,_ k:String)throws->JSONNumber { guard let n=v[k]?.number else { throw CompositionError(.registry,"validatedNumberMissing",pointer:pointer("",k)) };return n }
    private func string(_ v:JSONValue,_ k:String)throws->String { guard let n=v[k]?.string else { throw CompositionError(.registry,"validatedStringMissing",pointer:pointer("",k)) };return n }
    private func array(_ v:JSONValue,_ k:String)throws->[JSONValue] { guard let n=v[k]?.array else { throw CompositionError(.registry,"validatedArrayMissing",pointer:pointer("",k)) };return n }
    private func optArray(_ v:JSONValue,_ k:String)->[JSONValue] { v[k]?.array ?? [] }
    private func unique(_ a:[JSONValue],_ key:String,_ p:String)throws { var seen=Set<String>();for (i,v) in a.enumerated(){try req(seen.insert(try string(v,key)).inserted,"duplicate."+key,pointer(pointer(p,String(i)),key))} }
    private func asset(_ a:JSONValue,_ p:String)throws {
        let id=try string(a,"assetID"), kind=try string(a,"kind")
        guard let actual=bindings.kind(for:id) else { throw CompositionError(.semantic,"asset.missing",pointer:pointer(p,"assetID")) }
        try req(actual.rawValue==kind,"asset.kindMismatch",pointer:pointer(p,"kind"))
    }
    private func scalar(_ v:JSONValue,_ a:JSONValue,_ p:String)throws {
        try req(v["currency"]==nil || v["unit"]==nil,"scalar.currencyUnitConflict",p)
        if a["numberFormat"]?.string=="currency" { try req(v["currency"] != nil,"scalar.currencyRequired",p) }
    }
    private func comparable(_ a:JSONValue,_ b:JSONValue,_ p:String)throws { try req(a["unit"]==b["unit"] && a["currency"]==b["currency"],"comparison.units",p) }
    private func fields(_ x:JSONValue,_ p:String)throws { try unique(array(x,"fields"),"key",pointer(p,"fields")) }
    private func fact(_ x:JSONValue,_ p:String)throws { let g=try array(x,"groups");try unique(g,"id",pointer(p,"groups"));for (i,v) in g.enumerated(){try fields(v,pointer(pointer(p,"groups"),String(i)))} }
    private func slots(_ a:[JSONValue],_ p:String,_ depth:Int,atomic:Bool=false)throws {
        try unique(a,"id",p)
        for (i,s) in a.enumerated() {
            let sp=pointer(pointer(p,String(i)),"content"),c=try field(s,"content")
            if c["kind"]?.string=="component" {
                let child=try field(c,"request"),cp=pointer(sp,"request")
                if atomic { guard let id=ProfileID(rawValue:try string(child,"profile")) else { throw CompositionError(.registry,"unknownValidatedProfile") };try req(registry.descriptor(for:id)?.kind == .component,"collection.atomicOnly",cp) }
                try request(child,cp,depth+1)
            } else { try req(!atomic,"collection.externalGraphic",sp);try asset(field(c,"asset"),pointer(sp,"asset")) }
        }
    }
    private func pairedSlots(_ x:JSONValue,_ keys:[String],_ p:String,_ depth:Int)throws {
        let a=try keys.map { try field(x,$0) };try unique(a,"id",p)
        for (i,s) in a.enumerated(){try slots([s],pointer(p,keys[i]),depth)}
    }
    private func free(_ n:JSONValue,_ p:String,_ depth:Int,_ ids:inout Set<String>,_ count:inout Int)throws {
        count+=1;try req(count<=2048,"freeform.nodeBudget",p);try req(depth<=16,"freeform.depth",p)
        if let id=n["id"]?.string{try req(ids.insert(id).inserted,"freeform.duplicateID",pointer(p,"id"))}
        switch try string(n,"kind") {
        case "row","column","grid":for (i,c) in try array(n,"children").enumerated(){try free(c,pointer(pointer(p,"children"),String(i)),depth+1,&ids,&count)}
        case "overlay":for (i,c) in try array(n,"children").enumerated(){try free(field(c,"node"),pointer(pointer(pointer(p,"children"),String(i)),"node"),depth+1,&ids,&count)}
        case "image","graphic":try asset(field(n,"asset"),pointer(p,"asset"))
        case "component":try request(field(n,"request"),pointer(p,"request"),depth+1)
        case "rectangle":
            // Radius<=half of both bounds; all are bounded finite values. Compare exact decimal
            // by constructing half of width/height in the internal decimal domain via doubled radius.
            if let r=n["cornerRadius"]?.number {
                let w=try number(n,"width"),h=try number(n,"height")
                try req(try r.doubled()<=min(w,h),"freeform.cornerRadius",pointer(p,"cornerRadius"))
            }
        case "path":var opened=false;for (i,c) in try array(n,"commands").enumerated(){let op=try string(c,"op");if op=="M"{opened=true}else{try req(opened,"freeform.pathMove",pointer(pointer(p,"commands"),String(i)))};if op=="Z"{opened=false}}
        default:break
        }
    }
    private func request(_ r:JSONValue,_ p:String,_ depth:Int)throws {
        try req(depth<=16,"composition.depth",p);let x=try field(r,"input"),a=try field(r,"parameters"),ip=pointer(p,"input")
        if let f=r["frame"],let pad=f["padding"]?.number {
            try req(try pad.doubled()<min(number(f,"width"),number(f,"height")),"frame.padding",pointer(pointer(p,"frame"),"padding"))
        }
        guard let id=ProfileID(rawValue:try string(r,"profile")) else { throw CompositionError(.registry,"unknownValidatedProfile") }
        switch id {
        case .scalarCard:try scalar(x,a,ip)
        case .deltaCard:
            let c=try field(x,"current"),b=try field(x,"baseline");try scalar(c,a,pointer(ip,"current"));try scalar(b,a,pointer(ip,"baseline"));try comparable(c,b,ip)
            if a["deltaMode"]?.string=="relative" { try req(try number(b,"value")>JSONNumber(0),"delta.positiveBaseline",pointer(ip,"baseline")) }
        case .comparisonCard:let l=try field(x,"left"),right=try field(x,"right");try scalar(l,a,pointer(ip,"left"));try scalar(right,a,pointer(ip,"right"));try comparable(l,right,ip)
        case .progressCard:let lo=try number(x,"minimum"),hi=try number(x,"maximum"),v=try number(x,"value");try req(lo<hi && lo<=v && v<=hi,"progress.domain",ip)
        case .rangeCard:let lo=try number(x,"domainMin"),hi=try number(x,"domainMax"),l=try number(x,"lower"),u=try number(x,"upper");try req(lo<hi && lo<=l && l<=u && u<=hi,"range.domain",ip);if let z=x["reference"]?.number{try req(lo<=z && z<=hi,"range.reference",pointer(ip,"reference"))}
        case .keyValueCard:try fields(x,ip)
        case .factSheet:try fact(x,ip)
        case .checklistCard:try unique(array(x,"items"),"id",pointer(ip,"items"))
        case .figureCard:try asset(field(x,"asset"),pointer(ip,"asset"))
        case .metricStrip,.metricGrid,.executiveSummary:
            for (i,m) in try array(x,"metrics").enumerated(){try scalar(m,id == .executiveSummary ? .object([:]):a,pointer(pointer(ip,"metrics"),String(i)))};if id == .executiveSummary{try slots(optArray(x,"evidence"),pointer(ip,"evidence"),depth)}
        case .cardCollection:try slots(array(x,"cards"),pointer(ip,"cards"),depth,atomic:true)
        case .sideBySide:try pairedSlots(x,["left","right"],ip,depth)
        case .beforeAfter:try pairedSlots(x,["before","after"],ip,depth)
        case .scorecard:try unique(array(x,"scores"),"id",pointer(ip,"scores"))
        case .factBoard:try fact(field(x,"facts"),pointer(ip,"facts"));try slots(optArray(x,"evidence"),pointer(ip,"evidence"),depth)
        case .profileSheet:try fields(field(x,"identity"),pointer(ip,"identity"));try slots(optArray(x,"panels"),pointer(ip,"panels"),depth);if let portrait=x["portrait"]{try asset(portrait,pointer(ip,"portrait"))}
        case .explanatoryFigure:
            let f=try field(x,"figure"),e=try array(x,"explanations");try unique([f]+e,"id",ip);try slots([f],pointer(ip,"figure"),depth);try slots(e,pointer(ip,"explanations"),depth)
        case .figureGrid:let figures=try array(x,"figures");try unique(figures,"id",pointer(ip,"figures"));for(i,f) in figures.enumerated(){try asset(field(f,"asset"),pointer(pointer(pointer(ip,"figures"),String(i)),"asset"))}
        case .smallMultiples:
            let panels=try array(x,"panels"),d=try field(x,"domain"),lo=try number(d,"minimum"),hi=try number(d,"maximum");try req(lo<hi,"multiples.domain",pointer(ip,"domain"));try unique(panels,"id",pointer(ip,"panels"))
            guard let first=panels.first else { throw CompositionError(.registry,"missingPanel") };let fd=try field(first,"data"),obs=try array(fd,"observations"),labels=try obs.map{try string($0,"label")};try req(Set(labels).count==labels.count,"multiples.duplicateX",ip)
            for(i,panel) in panels.enumerated(){let pp=pointer(pointer(ip,"panels"),String(i)),data=try field(panel,"data"),o=try array(data,"observations");try req(try o.map{try string($0,"label")}==labels,"multiples.xLabels",pp);try req(data["unit"]==fd["unit"],"multiples.units",pp);for z in o{let n=try number(z,"value");try req(lo<=n && n<=hi,"multiples.outsideDomain",pp)}}
        case .multiPanelFigure:try slots(array(x,"panels"),pointer(ip,"panels"),depth)
        case .dashboardBoard:let sections=try array(x,"sections");try unique(sections,"id",pointer(ip,"sections"));for(i,s) in sections.enumerated(){try slots(array(s,"slots"),pointer(pointer(pointer(ip,"sections"),String(i)),"slots"),depth)}
        case .freeform:var ids=Set<String>(),count=0;try free(x,ip,depth,&ids,&count)
        case .trendCard,.statusCard,.quotationCard,.definitionCard,.calloutCard:break
        }
    }
}
