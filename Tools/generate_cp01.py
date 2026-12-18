#!/usr/bin/env python3
"""Deterministically generate native value types and exact bundled R0 schemas."""
import argparse,json,re,pathlib,sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
BASE='urn:swift-composition-graphics:r0:'
S={p.stem.split('.')[0]:json.loads(p.read_text()) for p in (ROOT/'Schemas/R0').glob('*.json')}
cat=json.loads((ROOT/'Catalogue/R0/profiles.json').read_text()); ids=[p['id'].split('.',1)[1] for p in cat['profiles']]
assert set(ids)==set(S['inputs']['$defs'])==set(S['parameters']['$defs'])
reserved={'class','struct','enum','extension','protocol','import','public','private','internal','func','let','var','case','default','switch','if','else','return','in','as','is','self','Type','repeat','operator','where','try','throw','catch','for','while','do','break','continue','subscript','defer','init','deinit','nil','true','false','some','any','associatedtype','open','static','inout','prefix','postfix','description'}
def pas(s):return ''.join(x[0].upper()+x[1:] for x in re.split(r'[-_. ]',s) if x)
def camel(s):p=pas(s);return p[0].lower()+p[1:]
def ident(s):return '`'+s+'`' if s in reserved else s
def q(s):return json.dumps(s,ensure_ascii=False)
common={'labeledScalar':'LabeledScalar','field':'RecordField','asset':'AssetReference','graphicAsset':'GraphicAssetReference','imageAsset':'ImageAssetReference','slot':'CompositionSlot','frame':'CompositionFrame','style':'CompositionStyle','position':'CompositionPosition','overflow':'OverflowPolicy'}
def refname(r):
 d,k=r.removeprefix(BASE).split('#/$defs/');return {'common':lambda:common[k],'inputs':lambda:pas(k)+'Input','freeform':lambda:'FreeformNode','request':lambda:'CompositionInstance','parameters':lambda:pas(k)+'Parameters'}[d]()
blocks={}
def emit(n,s):blocks[n]=s;return n
def fieldtype(s,n):
 if '$ref'in s:return refname(s['$ref'])
 if 'const'in s:return stringenum(n,[s['const']])
 if 'enum'in s:return stringenum(n,s['enum'])
 if 'oneOf'in s:return union(n,s['oneOf'])
 t=s.get('type')
 if isinstance(t,list):return 'JSONValue'
 if t=='array':return '['+fieldtype(s['items'],n+'Item')+']'
 if t=='object':
  if 'properties' not in s:return '[String: '+fieldtype(s['additionalProperties'],n+'Value')+']'
  return structure(n,s)
 return {'string':'String','number':'JSONNumber','integer':'Int','boolean':'Bool'}[t]
enum_codec = """    public init(from decoder: any Decoder) throws {
        let c=try decoder.singleValueContainer();try self.init(wire:.string(c.decode(String.self)))
    }
    public func encode(to encoder: any Encoder) throws { var c=encoder.singleValueContainer();try c.encode(rawValue) }"""
def stringenum(n,values):
 assert all(isinstance(v,str) for v in values)
 cases='\n'.join('    case '+ident(camel(v))+' = '+q(v) for v in values)
 return emit(n,f'public enum {n}: String, WireStringEnum, CaseIterable {{\n{cases}\n{enum_codec}\n}}')
def union(n,branches):
 disc=next(k for k in ('kind','op') if all(k in s['properties'] and ('const'in s['properties'][k] or len(s['properties'][k].get('enum',[]))==1) for s in branches))
 rows=[]
 for b in branches:
  x=b['properties'][disc];v=x.get('const',x.get('enum',[None])[0]);typ=structure(n+pas(v),b);rows.append((v,ident(camel(v)),typ))
 cases='\n'.join(f'    case {c}({t})' for _,c,t in rows)
 dec='\n'.join(f'        case {q(v)}: self = .{c}(try {t}(wire:wire))' for v,c,t in rows)
 enc='\n'.join(f'        case .{c}(let v): v.wireValue' for _,c,t in rows)
 return emit(n,f'''public indirect enum {n}: CompositionWireValue {{
{cases}
    public init(wire:JSONValue) throws {{
        switch wire[{q(disc)}]?.string {{
{dec}
        default: throw CompositionError(.schema,"discriminator",pointer:{q('/'+disc)})
        }}
    }}
    public var wireValue:JSONValue {{ switch self {{
{enc}
    }} }}
}}''')
def structure(n,s):
 props=s['properties'];req=set(s.get('required',[]));parts=[]
 for k,v in props.items():
  typ=fieldtype(v,n+pas(k));parts.append((k,ident(k),typ,k in req,v))
 decl='\n'.join(f'    public let {k}: {t}{"" if r else "?"}' for _,k,t,r,_ in parts)
 sig=', '.join(f'{k}: {t}{"" if r else "? = nil"}' + (f' = .{ident(camel(v["const"]))}' if r and 'const'in v else '') for _,k,t,r,v in parts)
 init='; '.join(f'self.{k}={k}' for _,k,_,_,_ in parts)
 keys=', '.join(q(k) for k,*_ in parts)
 dec='\n'.join(f'        {k}=try {"wireRead" if r else "wireOptional"}(o,{q(raw)},{t}.self)' for raw,k,t,r,_ in parts)
 enc='\n'.join(f'        o[{q(raw)}]={k}.wireValue' if r else f'        if let {k} {{ o[{q(raw)}]={k}.wireValue }}' for raw,k,t,r,_ in parts)
 return emit(n,f'''public struct {n}: CompositionWireValue {{
{decl}
    public init({sig}) {{ {init} }}
    public init(wire:JSONValue) throws {{
        let o=try wireObject(wire,[{keys}])
{dec}
    }}
    public var wireValue:JSONValue {{
        var o:[String:JSONValue]=[:]
{enc}
        return .object(o)
    }}
}}''')
for k,n in common.items():fieldtype(S['common']['$defs'][k],n)
branches=[v['then'] for v in S['freeform']['$defs']['node']['allOf']];union('FreeformNode',branches)
for d in ['inputs','parameters']:
 for k,s in S[d]['$defs'].items():
  n=pas(k)+('Input' if d=='inputs' else 'Parameters');t=fieldtype(s,n)
  if t!=n:emit(n,f'public typealias {n} = {t}')
P=[(k,ident(camel(k)),pas(k)) for k in ids]
profile='public enum ProfileID: String, WireStringEnum, CaseIterable, Hashable {\n'+'\n'.join(f'    case {c} = "composition.{k}"' for k,c,p in P)+'\n'+enum_codec+'\n}'
cases='\n'.join(f'    case {c}(input: {p}Input, parameters: {p}Parameters)' for _,c,p in P)
dec='\n'.join(f'        case .{c}: self = .{c}(input:try {p}Input(wire:input),parameters:try {p}Parameters(wire:parameters))' for _,c,p in P)
get='\n'.join(f'        case .{c}: .{c}' for _,c,p in P)
inp='\n'.join(f'        case .{c}(let input,_): input.wireValue' for _,c,p in P)
par='\n'.join(f'        case .{c}(_,let parameters): parameters.wireValue' for _,c,p in P)
payload=f'''public indirect enum ProfileDeclaration: Equatable, Sendable {{
{cases}
    public init(profile:ProfileID,input:JSONValue,parameters:JSONValue) throws {{ switch profile {{
{dec}
    }} }}
    public var profile:ProfileID {{ switch self {{
{get}
    }} }}
    public var inputWire:JSONValue {{ switch self {{
{inp}
    }} }}
    public var parametersWire:JSONValue {{ switch self {{
{par}
    }} }}
}}'''
outputs={ROOT/'Sources/CompositionCore/GeneratedProfiles.swift':('// Generated by Tools/generate_cp01.py; do not edit.\n\n'+profile+'\n\n'+'\n\n'.join(blocks.values())+'\n\n'+payload+'\n').encode()}
for p in (ROOT/'Schemas/R0').glob('*.json'):outputs[ROOT/'Sources/CompositionCore/Resources/R0'/p.name]=p.read_bytes()
outputs[ROOT/'Sources/CompositionCore/Resources/R0/profiles.json']=(ROOT/'Catalogue/R0/profiles.json').read_bytes()
outputs[ROOT/'Tests/CompositionCoreTests/Fixtures/specimens.json']=(ROOT/'Examples/Catalog/R0/specimens.json').read_bytes()
a=argparse.ArgumentParser();a.add_argument('--check',action='store_true');args=a.parse_args()
for p,b in outputs.items():
 if args.check:
  if not p.is_file() or p.read_bytes()!=b:sys.exit('generated drift: '+str(p.relative_to(ROOT)))
 else:p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b)
print('CP01 generated projection',len(ids),'profiles',len(blocks),'native named types',len(outputs),'files')
