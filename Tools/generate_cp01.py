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
DOCS={}
COMMON_DOCS={'labeledScalar':'A titled number with an optional unit or ISO 4217 currency code.','field':'One labeled value of a record: text, number, Boolean or null (shown as missing).','asset':'A caller-bound image or graphic, named by asset ID, with its alternative text.','graphicAsset':'A caller-bound static graphic, named by asset ID, with its alternative text.','imageAsset':'A caller-bound raster image, named by asset ID, with its alternative text.','slot':'A place in a composite: a nested component request or a bound graphic asset.','frame':'The size of the drawing surface and its inner padding.','style':'Theme name, surface variant and token overrides for the composition.','position':'A point in the frame, in the frame\'s unit.','overflow':'What happens to content that does not fit: an error, or explicit clipping with a diagnostic.'}
FIELD_DOCS={'title':'The visible title.','value':'The value shown.','unit':'A unit written after the value, such as `ms` or `°C`.','currency':'An ISO 4217 currency code, such as `EUR`; needed for the currency format.','label':'The visible label.','key':'A stable key, unique within its record.','id':'A stable identifier, unique among its siblings.','alt':'Alternative text describing the asset.','assetID':'The ID under which the caller binds the asset.','kind':'The discriminator naming this value\'s case.','heading':'The visible heading.','caption':'A caption shown with the content.','children':'Child nodes, drawn in order.','gap':'Space between children, in the frame\'s unit.','columns':'The number of columns.','locale':'A BCP 47 language tag for number formatting, such as `de-DE`.','width':'Width in the frame\'s unit.','height':'Height in the frame\'s unit.','padding':'Inner padding in the frame\'s unit.','request':'The nested component request.','asset':'The bound asset.','content':'What the slot holds.','role':'A semantic role resolved in the style context.','styleRef':'A named style in the style context.','align':'Alignment of the content.','alignment':'Alignment of the content.','orientation':'Whether the layout runs horizontally or vertically.','numberFormat':'How numbers are written.'}
FIELD_DOCS.update({'to': 'The end point of the segment.', 'op': 'The path command.', 'panels': 'The panels, in order.', 'metrics': 'The metrics, in order.', 'indicator': 'How the state is shown.', 'x': 'Horizontal position.', 'y': 'Vertical position.', 'titlePosition': 'Whether the title is above or below the value.', 'right': 'The right-hand value.', 'points': 'The vertices, in order.', 'nullLabel': 'The text shown for a missing (null) value.', 'minimum': 'The lower bound.', 'maximum': 'The upper bound.', 'lineMode': 'How consecutive observations are joined: straight lines or steps.', 'left': 'The left-hand value.', 'fit': 'How the asset fills its box: contain or cover.', 'fields': 'The fields, in order.', 'evidence': 'Supporting panels shown with the main content.', 'variant': 'The surface: plain, outlined or filled.', 'upper': 'The upper end of the interval.', 'typography': 'Typography token overrides by role.', 'tokens': 'Design token overrides.', 'theme': 'The name of the theme in the style context.', 'term': 'The term being defined.', 'target': 'The target value.', 'subtitle': 'A line below the name.', 'subject': 'What the two states belong to.', 'status': 'The semantic status; it never replaces the visible label.', 'statusLabel': 'The visible text of the status.', 'state': "The item's explicit state.", 'source': 'Where the quote comes from.', 'slots': 'The panels of the section, in order.', 'size': "The size, in the frame's unit.", 'showValue': 'Whether the value is shown.', 'showUnits': 'Whether units are shown after values.', 'showTitle': 'Whether the title is shown.', 'showSummary': 'Whether a count of completed items is shown.', 'showSource': 'Whether the source is shown.', 'showReference': 'Whether the reference marker is shown.', 'showLast': 'Whether the last observation is shown as a number.', 'showGroupHeadings': 'Whether group headings are shown.', 'showFraction': 'Whether the value is shown as a fraction of the maximum.', 'showEndpoints': 'Whether the first and last labels are shown.', 'showDifference': 'Whether the absolute difference is shown.', 'showDetail': 'Whether the detail is shown.', 'showDelta': 'Whether the difference to the target is shown.', 'showCredit': 'Whether the credit is shown.', 'showContext': 'Whether the context is shown.', 'showConclusion': 'Whether the conclusion is shown.', 'showCaptions': 'Whether captions are shown.', 'showCaption': 'Whether the caption is shown.', 'showAttribution': 'Whether the attribution is shown.', 'sections': 'The sections, in order.', 'sectionGap': "Space between sections, in the frame's unit.", 'scores': 'The scores, in order.', 'rightLabel': 'The label of the right panel.', 'reference': 'A reference value marked in the domain.', 'quote': 'The quoted text, as supplied.', 'portrait': 'An image of the subject.', 'portraitPosition': 'Whether the portrait is beside or above the name.', 'panelProfile': 'The profile every panel uses.', 'panelLabels': 'How panels are labeled: by ID, alphabetically, or not at all.', 'overflow': 'What happens to content that does not fit.', 'observations': 'The observations, in order.', 'node': 'The positioned node.', 'name': "The subject's name.", 'metricColumns': 'The number of metric columns.', 'message': 'The message text.', 'meaning': 'The semantic emphasis of the message.', 'lower': 'The lower end of the interval.', 'length': "The length of the rule, in the frame's unit.", 'leftLabel': 'The label of the left panel.', 'labelPosition': 'Whether labels are beside or above values.', 'items': 'The items, in order.', 'identity': "The subject's identity fields.", 'groups': 'The groups, in order.', 'from': 'The start point of the segment.', 'figures': 'The figures, in order.', 'figure': 'The primary graphic.', 'facts': 'The factual record.', 'explanations': 'The explanatory panels, in order.', 'explanationPosition': 'Where the explanations sit relative to the figure.', 'equalWidth': 'Whether both panels get the same width.', 'domain': 'The shared value domain of every panel.', 'domainMin': 'The lower end of the domain.', 'domainMax': 'The upper end of the domain.', 'direction': 'Whether higher, lower or neither is better.', 'dimension': 'Dimension token overrides by role.', 'detail': 'A line of detail below the status.', 'desirability': 'Whether an increase is good, bad or neutral.', 'deltaSign': 'Whether positive deltas get a plus sign.', 'deltaMode': 'Whether the delta is absolute or relative to the baseline.', 'definition': 'The definition text.', 'data': "The panel's trend input.", 'current': 'The current value.', 'credit': 'Credit for the asset.', 'cornerRadius': "The corner radius, in the frame's unit.", 'control': 'The control point of the curve.', 'context': 'Where the term is used.', 'conclusion': 'The stated conclusion.', 'commands': 'The path commands, in order.', 'color': 'Color token overrides by role.', 'cards': 'The cards, in order.', 'captionPosition': 'Whether the caption is above or below.', 'before': 'The earlier state.', 'beforeLabel': 'The label of the earlier state.', 'baseline': 'The value compared against.', 'attribution': 'Who said or wrote it.', 'after': 'The later state.', 'afterLabel': 'The label of the later state.', 'actual': 'The measured value.'})
def wordtype(t):
 return {'String':'text','JSONNumber':'an exact JSON number','Int':'an integer','Bool':'a Boolean','JSONValue':'any JSON value'}.get(t,'``'+t.strip('[]?')+'``' if not t.startswith('[') else ('a map of text to '+wordtype(t[1:-1].split(': ',1)[1]) if ': ' in t else 'a list of '+wordtype(t[1:-1])))
def fielddoc(k,v,t,r,n=''):
 bits=[v.get('description') or FIELD_DOCS.get(n+'.'+k) or FIELD_DOCS.get(k,'The `'+k+'` field.')]
 rules=[]
 for a,w in (('minimum','at least'),('exclusiveMinimum','greater than'),('maximum','at most')):
  if a in v:rules.append(w+' '+str(v[a]))
 for a,w in (('minLength','at least {} characters'),('maxLength','at most {} characters'),('minItems','at least {} items'),('maxItems','at most {} items')):
  if a in v:rules.append(w.format(v[a]))
 if 'pattern' in v:rules.append('matching `'+v['pattern']+'`')
 if 'enum' in v and len(v['enum'])>1:rules.append('one of '+', '.join('`'+str(x)+'`' for x in v['enum']))
 tail=('Required' if r else 'Optional')+', '+wordtype(t)+(', '+', '.join(rules) if rules else '')+'.'
 if 'default' in v:tail+=' Default: `'+json.dumps(v['default'],ensure_ascii=False)+'`.'
 return '\n'.join('    /// '+line for line in (bits[0].rstrip('.')+'.').split('\n'))+'\n    ///\n    /// '+tail
FIELD_DOCS['CompositionFrame.unit']='The unit of every length in the request: `pt`, or `px` counted as points'
def typedoc(n):
 return '\n'.join(('/// '+line).rstrip() for line in DOCS.get(n,'A wire value of the R0 contract.').split('\n'))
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
enum_codec = """    /// Decodes the wire string; unknown values are rejected.
    public init(from decoder: any Decoder) throws {
        let c=try decoder.singleValueContainer();try self.init(wire:.string(c.decode(String.self)))
    }
    /// Encodes the wire string.
    public func encode(to encoder: any Encoder) throws { var c=encoder.singleValueContainer();try c.encode(rawValue) }"""
def stringenum(n,values):
 assert all(isinstance(v,str) for v in values)
 cases='\n'.join('    /// The wire value `'+v+'`.\n    case '+ident(camel(v))+' = '+q(v) for v in values)
 return emit(n,typedoc(n)+'\n///\n/// Wire values: '+', '.join('`'+v+'`' for v in values)+f'.\npublic enum {n}: String, WireStringEnum, CaseIterable {{\n{cases}\n{enum_codec}\n}}')
def union(n,branches):
 disc=next(k for k in ('kind','op') if all(k in s['properties'] and ('const'in s['properties'][k] or len(s['properties'][k].get('enum',[]))==1) for s in branches))
 rows=[]
 for b in branches:
  x=b['properties'][disc];v=x.get('const',x.get('enum',[None])[0]);DOCS.setdefault(n+pas(v),'The `'+v+'` case of ``'+n+'``.');typ=structure(n+pas(v),b);rows.append((v,ident(camel(v)),typ))
 cases='\n'.join(f'    /// `{disc}: "{v}"`.\n    case {c}({t})' for v,c,t in rows)
 dec='\n'.join(f'        case {q(v)}: self = .{c}(try {t}(wire:wire))' for v,c,t in rows)
 enc='\n'.join(f'        case .{c}(let v): v.wireValue' for _,c,t in rows)
 return emit(n,typedoc(n)+f'''
public indirect enum {n}: CompositionWireValue {{
{cases}
    /// Reads the case named by `{disc}`; an unknown `{disc}` is rejected.
    public init(wire:JSONValue) throws {{
        switch wire[{q(disc)}]?.string {{
{dec}
        default: throw CompositionError(.schema,"discriminator",pointer:{q('/'+disc)})
        }}
    }}
    /// The case as wire JSON.
    public var wireValue:JSONValue {{ switch self {{
{enc}
    }} }}
}}''')
def structure(n,s):
 props=s['properties'];req=set(s.get('required',[]));parts=[]
 for k,v in props.items():
  DOCS.setdefault(n+pas(k),'The `'+k+'` value of ``'+n+'``.');DOCS.setdefault(n+pas(k)+'Item','One element of the `'+k+'` list of ``'+n+'``.');DOCS.setdefault(n+pas(k)+'Value','One value of the `'+k+'` map of ``'+n+'``.')
  typ=fieldtype(v,n+pas(k));parts.append((k,ident(k),typ,k in req,v))
 decl='\n'.join(fielddoc(raw,v,t,r,n)+f'\n    public let {k}: {t}{"" if r else "?"}' for raw,k,t,r,v in parts)
 sig=', '.join(f'{k}: {t}{"" if r else "? = nil"}' + (f' = .{ident(camel(v["const"]))}' if r and 'const'in v else '') for _,k,t,r,v in parts)
 init='; '.join(f'self.{k}={k}' for _,k,_,_,_ in parts)
 keys=', '.join(q(k) for k,*_ in parts)
 dec='\n'.join(f'        {k}=try {"wireRead" if r else "wireOptional"}(o,{q(raw)},{t}.self)' for raw,k,t,r,_ in parts)
 enc='\n'.join(f'        o[{q(raw)}]={k}.wireValue' if r else f'        if let {k} {{ o[{q(raw)}]={k}.wireValue }}' for raw,k,t,r,_ in parts)
 return emit(n,typedoc(n)+f'''
public struct {n}: CompositionWireValue {{
{decl}
    /// Creates the value from its fields; ``CompositionCodec`` admits it.
    public init({sig}) {{ {init} }}
    /// Reads wire JSON; unknown and missing required fields are rejected.
    public init(wire:JSONValue) throws {{
        let o=try wireObject(wire,[{keys}])
{dec}
    }}
    /// The value as wire JSON, without absent optional fields.
    public var wireValue:JSONValue {{
        var o:[String:JSONValue]=[:]
{enc}
        return .object(o)
    }}
}}''')
for k,n in common.items():DOCS[n]=COMMON_DOCS[k]
DOCS['FreeformNode']='A node of a freeform composition, one case per node kind.\n\nContainers (`row`, `column`, `grid`, `overlay`) hold children; leaves draw text, rules,\nspace, shapes, assets or a nested component request.'
for p in cat['profiles']:
 k=p['id'].split('.',1)[1]
 DOCS[pas(k)+'Input']='The input of the '+p['name']+' profile (`'+p['id']+'`): '+p['intent'][0].lower()+p['intent'][1:]+'\n\nRecipe: '+p['recipe']+'.'
 DOCS[pas(k)+'Parameters']='The parameters of the '+p['name']+' profile (`'+p['id']+'`). Omitted parameters take\ntheir schema defaults; see ``ProfileRegistry/effectiveParameters(_:)``.'
for k,n in common.items():fieldtype(S['common']['$defs'][k],n)
branches=[v['then'] for v in S['freeform']['$defs']['node']['allOf']];union('FreeformNode',branches)
for d in ['inputs','parameters']:
 for k,s in S[d]['$defs'].items():
  n=pas(k)+('Input' if d=='inputs' else 'Parameters');t=fieldtype(s,n)
  if t!=n:emit(n,typedoc(n)+f'\npublic typealias {n} = {t}')
P=[(k,ident(camel(k)),pas(k)) for k in ids]
profile='/// The 29 R0 profiles, by their catalogue ID.\n'+'public enum ProfileID: String, WireStringEnum, CaseIterable, Hashable {\n'+'\n'.join(f'    /// `composition.{k}`: '+next(x['intent'] for x in cat['profiles'] if x['id']=='composition.'+k)+f'\n    case {c} = "composition.{k}"' for k,c,p in P)+'\n'+enum_codec+'\n}'
cases='\n'.join(f'    /// A `composition.{k}` declaration.\n    case {c}(input: {p}Input, parameters: {p}Parameters)' for k,c,p in P)
dec='\n'.join(f'        case .{c}: self = .{c}(input:try {p}Input(wire:input),parameters:try {p}Parameters(wire:parameters))' for _,c,p in P)
get='\n'.join(f'        case .{c}: .{c}' for _,c,p in P)
inp='\n'.join(f'        case .{c}(let input,_): input.wireValue' for _,c,p in P)
par='\n'.join(f'        case .{c}(_,let parameters): parameters.wireValue' for _,c,p in P)
payload=f'''/// A profile with its typed input and parameters; the two cannot disagree.
public indirect enum ProfileDeclaration: Equatable, Sendable {{
{cases}
    /// Reads the input and parameters of `profile` from wire JSON.
    public init(profile:ProfileID,input:JSONValue,parameters:JSONValue) throws {{ switch profile {{
{dec}
    }} }}
    /// The declared profile.
    public var profile:ProfileID {{ switch self {{
{get}
    }} }}
    /// The input as wire JSON.
    public var inputWire:JSONValue {{ switch self {{
{inp}
    }} }}
    /// The parameters as wire JSON, as authored (without defaults).
    public var parametersWire:JSONValue {{ switch self {{
{par}
    }} }}
}}'''
def catalog_article():
 def fields(sch):
  sch=S['inputs']['$defs'][sch] if isinstance(sch,str) else sch
  while '$ref' in sch:
   d,k=sch['$ref'].removeprefix(BASE).split('#/$defs/');sch=S[d]['$defs'][k]
  if 'properties' not in sch:return '—'
  req=set(sch.get('required',[]))
  return ', '.join(('`'+k+'`' if k in req else '`'+k+'`?') for k in sch['properties'])
 def params(k):
  sch=S['parameters']['$defs'][k]
  return ', '.join('`'+x+'`' for x in sch.get('properties',{})) or '—'
 out=['# Profile catalogue','','The 29 R0 profiles by family: what each declares and the fields of its input and parameters.','','## Overview','',
  'Generated by `Tools/generate_cp01.py` from `Catalogue/R0/profiles.json` and the R0 schemas; do not edit.',
  'Input fields marked `?` are optional; every parameter is optional and takes its schema default.',
  'The Swift case is the ``ProfileID`` and ``ProfileDeclaration`` case of the profile.','']
 for f in cat['families']:
  ps=[p for p in cat['profiles'] if p['familyID']==f['id']]
  if not ps:continue
  out+=['## '+f['name'],'',f['intent'].rstrip('.')+'.','']
  for p in ps:
   k=p['id'].split('.',1)[1]
   out+=['### '+p['name'],'','`'+p['id']+'`, Swift case `.'+ident(camel(k))+'`, a '+p['kind']+'. '+p['intent'],'',
    '- Recipe: '+p['recipe']+'.','- Input: '+('one ``FreeformNode`` tree, its `kind` naming the node (see <doc:RequestFormat>)' if p['kind']=='freeform' else fields(k))+'.','- Parameters: '+params(k)+'.','']
 return '\n'.join(out).rstrip()+'\n'
outputs={ROOT/'Sources/CompositionCore/GeneratedProfiles.swift':('// Generated by Tools/generate_cp01.py; do not edit.\n\n'+profile+'\n\n'+'\n\n'.join(blocks.values())+'\n\n'+payload+'\n').encode()}
for p in (ROOT/'Schemas/R0').glob('*.json'):outputs[ROOT/'Sources/CompositionCore/Resources/R0'/p.name]=p.read_bytes()
outputs[ROOT/'Sources/CompositionCore/Documentation.docc/ProfileCatalog.md']=catalog_article().encode()
outputs[ROOT/'Sources/CompositionCore/Resources/R0/profiles.json']=(ROOT/'Catalogue/R0/profiles.json').read_bytes()
outputs[ROOT/'Tests/CompositionCoreTests/Fixtures/specimens.json']=(ROOT/'Examples/Catalog/R0/specimens.json').read_bytes()
a=argparse.ArgumentParser();a.add_argument('--check',action='store_true');args=a.parse_args()
for p,b in outputs.items():
 if args.check:
  if not p.is_file() or p.read_bytes()!=b:sys.exit('generated drift: '+str(p.relative_to(ROOT)))
 else:p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b)
print('CP01 generated projection',len(ids),'profiles',len(blocks),'native named types',len(outputs),'files')
