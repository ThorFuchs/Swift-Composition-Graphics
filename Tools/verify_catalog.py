#!/usr/bin/env python3
"""Offline schema and bounded semantic qualification, not renderer qualification."""
import argparse, copy, hashlib, json, math, sys
from collections import Counter
from pathlib import Path
from jsonschema import Draft202012Validator, ValidationError
from referencing import Registry, Resource
ROOT=Path(__file__).resolve().parents[1]
BASE='urn:swift-composition-graphics:r0:'

def no_duplicates(pairs):
    result={}
    for key,value in pairs:
        req(key not in result,'duplicate JSON object member');result[key]=value
    return result

def read(p): return json.loads((ROOT/p).read_text(encoding='utf-8'),parse_constant=lambda x: fail('non-finite JSON constant'),object_pairs_hook=no_duplicates)
def fail(msg): raise ValueError(msg)
def req(ok,msg):
    if not ok: fail(msg)
def unique(vals,what):
    vals=list(vals);req(len(vals)==len(set(vals)),f'duplicate {what}')
SCHEMAS={s['$id']:s for p in sorted((ROOT/'Schemas/R0').glob('*.schema.json')) for s in [read(p.relative_to(ROOT))]}
REG=Registry().with_resources([(uri,Resource.from_contents(s)) for uri,s in SCHEMAS.items()])
for s in SCHEMAS.values(): Draft202012Validator.check_schema(s)
CAT=read('Catalogue/R0/profiles.json'); EX=read('Examples/Catalog/R0/specimens.json')
PROFILES={p['id']:p for p in CAT['profiles']}; BINDINGS={a['assetID']:a for a in EX['assetBindings']}
VALID=Draft202012Validator(SCHEMAS[BASE+'request'],registry=REG)

def sv(uri,x): Draft202012Validator({'$ref':uri},registry=REG).validate(x)
def budget(x,depth=0,c=None):
    if c is None: c=[0]
    c[0]+=1;req(c[0]<=25000,'JSON item budget exceeded');req(depth<=48,'JSON depth budget exceeded')
    if isinstance(x,dict):
        for v in x.values():budget(v,depth+1,c)
    elif isinstance(x,list):
        for v in x:budget(v,depth+1,c)
    elif isinstance(x,float):req(math.isfinite(x),'non-finite number')
    elif isinstance(x,int) and not isinstance(x,bool):req(abs(x)<=10**100,'integer magnitude exceeds reference validator limit')

def asset(a):
    b=BINDINGS.get(a['assetID']);req(b is not None,'missing asset binding');req(a['kind']==b['kind'],'asset kind mismatch')
    req((ROOT/'Examples/Catalog/R0'/b['path']).is_file(),'fixture asset bytes absent')
def comparable(a,b):
    req(a.get('unit')==b.get('unit') and a.get('currency')==b.get('currency'),'incompatible comparison units/currencies')
def scalar(v,params):
    req(not ('currency' in v and 'unit' in v),'scalar currency and unit conflict')
    if params.get('numberFormat')=='currency':req('currency' in v,'currency format requires source currency')
def fields(data):unique((x['key'] for x in data['fields']),'field key')
def fact(data):
    unique((g['id'] for g in data['groups']),'group ID')
    for g in data['groups']:fields(g) # field keys scoped to group, not global

def slot_list(slots,depth,atomic=False):
    unique((s['id'] for s in slots),'slot ID')
    for s in slots:
        c=s['content']
        if c['kind']=='component':
            if atomic:req(PROFILES[c['request']['profile']]['kind']=='component','card collection requires atomic component')
            sem(c['request'],depth+1)
        else:
            req(not atomic,'card collection cannot contain external graphic')
            asset(c['asset'])

def free(node,depth=0,ids=None,count=None):
    if ids is None:ids=set()
    if count is None:count=[0]
    count[0]+=1;req(count[0]<=2048,'freeform node budget');req(depth<=16,'freeform depth budget')
    if 'id' in node:req(node['id'] not in ids,'duplicate freeform node ID');ids.add(node['id'])
    k=node['kind']
    if k in ('row','column','grid'):
        for child in node['children']:free(child,depth+1,ids,count)
    elif k=='overlay':
        for child in node['children']:free(child['node'],depth+1,ids,count)
    elif k in ('image','graphic'):asset(node['asset'])
    elif k=='component':sem(node['request'],depth+1)
    elif k=='rectangle':req(node.get('cornerRadius',0)<= min(node['width'],node['height'])/2,'corner radius exceeds size')
    elif k=='path':
        opened=False
        for command in node['commands']:
            op=command['op']
            if op=='M':opened=True
            else:req(opened,'path must begin/restart with move')
            if op=='Z':opened=False

def sem(r,depth=0):
    req(depth<=16,'composition nesting budget'); p=r['profile'].removeprefix('composition.');x=r['input'];a=r['parameters']
    if 'frame' in r:
        f=r['frame'];pad=f.get('padding',0);req(2*pad<min(f['width'],f['height']),'padding leaves no positive content area')
    if p=='scalar-card':scalar(x,a)
    elif p=='delta-card':
        scalar(x['current'],a);scalar(x['baseline'],a);comparable(x['current'],x['baseline'])
        if a.get('deltaMode','absolute')=='relative':req(x['baseline']['value']>0,'relative delta requires positive baseline')
    elif p=='comparison-card':
        scalar(x['left'],a);scalar(x['right'],a);comparable(x['left'],x['right'])
    elif p=='progress-card':req(x['minimum']<x['maximum'] and x['minimum']<=x['value']<=x['maximum'],'progress outside increasing domain')
    elif p=='range-card':
        req(x['domainMin']<x['domainMax'] and x['domainMin']<=x['lower']<=x['upper']<=x['domainMax'],'range outside ordered domain')
        req('reference' not in x or x['domainMin']<=x['reference']<=x['domainMax'],'reference outside domain')
    elif p=='key-value-card':fields(x)
    elif p=='fact-sheet':fact(x)
    elif p=='checklist-card':unique((i['id'] for i in x['items']),'item ID')
    elif p=='figure-card':asset(x['asset'])
    elif p in ('metric-strip','metric-grid','executive-summary'):
        for m in x['metrics']:scalar(m,a if p!='executive-summary' else {})
        if p=='executive-summary':slot_list(x.get('evidence',[]),depth)
    elif p=='card-collection':slot_list(x['cards'],depth,atomic=True)
    elif p=='side-by-side':slot_list([x['left'],x['right']],depth)
    elif p=='before-after':slot_list([x['before'],x['after']],depth)
    elif p=='scorecard':unique((s['id'] for s in x['scores']),'score ID')
    elif p=='fact-board':fact(x['facts']);slot_list(x.get('evidence',[]),depth)
    elif p=='profile-sheet':
        fields(x['identity']);slot_list(x.get('panels',[]),depth)
        if 'portrait' in x:asset(x['portrait'])
    elif p=='explanatory-figure':slot_list([x['figure'],*x['explanations']],depth)
    elif p=='figure-grid':
        unique((s['id'] for s in x['figures']),'figure ID')
        for s in x['figures']:asset(s['asset'])
    elif p=='small-multiples':
        unique((s['id'] for s in x['panels']),'panel ID');d=x['domain'];req(d['minimum']<d['maximum'],'non-increasing shared domain')
        labels=[v['label'] for v in x['panels'][0]['data']['observations']];unique(labels,'shared x label')
        unit=x['panels'][0]['data'].get('unit')
        for q in x['panels']:
            o=q['data']['observations'];req([v['label'] for v in o]==labels,'small multiples x label mismatch');req(q['data'].get('unit')==unit,'small multiples unit mismatch')
            req(all(d['minimum']<=v['value']<=d['maximum'] for v in o),'small multiples value outside shared domain')
    elif p=='multi-panel-figure':slot_list(x['panels'],depth)
    elif p=='dashboard-board':
        unique((s['id'] for s in x['sections']),'section ID')
        for s in x['sections']:slot_list(s['slots'],depth)
    elif p=='freeform':free(x,depth)

def validate(r):
    budget(r);VALID.validate(r);p=PROFILES[r['profile']];sv(p['inputSchema'],r['input']);sv(p['parametersSchema'],r['parameters']);sem(r)

def check_refs(x):
    if isinstance(x,list):
        for y in x:check_refs(y)
    elif isinstance(x,dict):
        if '$ref' in x and not x['$ref'].startswith('#'):
            uri,frag=x['$ref'].split('#',1);s=SCHEMAS[uri]
            for k in frag.strip('/').split('/'):
                s=s[k]
        for v in x.values():check_refs(v)

def main():
    parser=argparse.ArgumentParser();parser.add_argument('--write-receipt',action='store_true');args=parser.parse_args()
    req(len(PROFILES)==len(CAT['profiles']),'duplicate profile IDs');req(len(PROFILES)==29,'profile count drift');req(len(SCHEMAS)==5,'schema document count drift')
    families={f['id'] for f in CAT['families']};req(len(families)==len(CAT['families']),'duplicate family')
    req({p['familyID'] for p in PROFILES.values()}==families,'orphan family')
    for s in SCHEMAS.values():check_refs(s)
    for name in ('inputs','parameters'):
        req(set(SCHEMAS[BASE+name]['$defs'])=={k.removeprefix('composition.') for k in PROFILES},'schema/profile crosswalk drift')
    for p in PROFILES.values():
        req(p['status']=='design-profile-not-admitted','incorrect admission claim');unique(p['styleRoles'],'style role');check_refs({'$ref':p['instanceSchema']})
    unique((s['id'] for s in EX['specimens']),'specimen ID');unique((s['assetID'] for s in EX['assetBindings']),'asset binding ID')
    allcases={}
    for s in EX['specimens']:
        r=s['request'];req(s['id']==r['profile']+'.'+s['tier'],'specimen identity mismatch');validate(r);allcases[s['id']]=r
    req(set(allcases)=={p+'.'+t for p in PROFILES for t in ('simple','advanced','showcase')},'incomplete tier coverage')
    def case(name,tier='simple'):return copy.deepcopy(allcases['composition.'+name+'.'+tier])
    node_kinds=set()
    def visit_node(n):
        node_kinds.add(n['kind'])
        if n['kind'] in ('row','column','grid'):
            for c in n['children']:visit_node(c)
        elif n['kind']=='overlay':
            for c in n['children']:visit_node(c['node'])
    for tier in ('simple','advanced','showcase'):visit_node(case('freeform',tier)['input'])
    req(node_kinds==set(SCHEMAS[BASE+'freeform']['$defs']['node']['properties']['kind']['enum']),'missing freeform positive kind coverage')
    negative=[]
    def reject(name,r,expected):
        try:validate(r)
        except ValidationError:
            req(expected=='schema',f'{name}: expected semantic, got schema rejection');negative.append({'id':name,'layer':'schema'})
        except ValueError as e:
            req(expected!='schema' and expected in str(e),f'{name}: wrong rejection {e}');negative.append({'id':name,'layer':'semantic','reason':str(e)})
        else:fail('negative admitted: '+name)
    r=case('scalar-card');r['input']['value']='1280';reject('scalar-not-number',r,'schema')
    r=case('scalar-card');r['parameters']['color']='red';reject('style-leaks-into-parameters',r,'schema')
    r=case('scalar-card');r['profile']='composition.no-such-profile';reject('unknown-profile',r,'schema')
    r=case('scalar-card');r['input']['foo']=1;reject('unknown-input-field',r,'schema')
    r=case('scalar-card');r['frame']['width']=0;reject('zero-frame',r,'schema')
    r=case('scalar-card');r['frame']['padding']=1000;reject('padding-overflow',r,'padding')
    r=case('scalar-card');r['parameters']['numberFormat']='currency';reject('unbound-currency',r,'currency format')
    r=case('delta-card','advanced');r['input']['baseline']['value']=0;reject('zero-relative-baseline',r,'positive baseline')
    r=case('comparison-card');r['input']['right']['unit']='kg';reject('comparison-units',r,'incompatible')
    r=case('progress-card');r['input']['value']=11;reject('progress-over-domain',r,'progress outside')
    r=case('range-card');r['input']['lower']=90;reject('reversed-range',r,'range outside')
    r=case('key-value-card');r['input']['fields']*=2;reject('duplicate-field',r,'duplicate field')
    r=case('figure-card');r['input']['asset']['assetID']='not-bound';reject('unknown-asset',r,'missing asset')
    r=case('figure-card');r['input']['asset']['kind']='graphic';reject('asset-kind-mismatch',r,'asset kind mismatch')
    r=case('card-collection');r['input']['cards'].append(copy.deepcopy(r['input']['cards'][0]));reject('duplicate-slot',r,'duplicate slot')
    r=case('card-collection');r['input']['cards'][0]=case('figure-grid')['input']['figures'][0];reject('bad-slot-shape',r,'schema')
    r=case('card-collection');r['input']['cards'][0]=case('multi-panel-figure','advanced')['input']['panels'][2];reject('nonlocal-card',r,'cannot contain external')
    r=case('card-collection');r['input']['cards'][0]['content']['request']={k:v for k,v in case('metric-grid').items() if k not in ('schemaVersion','frame')};reject('nonatom-card',r,'atomic component')
    r=case('small-multiples');r['input']['panels'][1]['data']['observations'][0]['label']='Different';reject('shared-x-mismatch',r,'x label mismatch')
    r=case('small-multiples');r['input']['panels'][1]['data']['observations'][0]['value']=999;reject('shared-y-overflow',r,'outside shared domain')
    r=case('small-multiples');r['input']['panels'][1]['data']['unit']='ms';reject('shared-unit-mismatch',r,'unit mismatch')
    r=case('freeform');r['input']={'kind':'script','value':'not permitted'};reject('unknown-node',r,'schema')
    r=case('freeform');r['input']={'kind':'image','src':'https://example.invalid','width':10,'height':10};reject('remote-image',r,'schema')
    r=case('freeform');r['input']={'kind':'path','commands':[{'op':'L','to':{'x':1,'y':1}}]};reject('path-without-move',r,'path must')
    r=case('freeform');r['input']['children'][0]['id']='a';r['input']['children'][1]['id']='a';reject('duplicate-node-id',r,'duplicate freeform')
    r=case('freeform');r['input']={'kind':'rectangle','width':10,'height':10,'cornerRadius':6};reject('oversize-radius',r,'corner radius')
    r=case('freeform');r['input']={'kind':'text','value':'x','onClick':'do something'};reject('action-property',r,'schema')
    r=case('freeform');n={'kind':'text','value':'x'}
    for _ in range(17):n={'kind':'column','children':[n]}
    r['input']=n;reject('node-depth-limit',r,'freeform depth')
    try:json.loads('{"value":1,"value":2}',object_pairs_hook=no_duplicates)
    except ValueError as e:
        req('duplicate JSON object member' in str(e),'duplicate member wrong diagnostic');negative.append({'id':'duplicate-json-member','layer':'decode','reason':str(e)})
    else:fail('duplicate JSON member accepted')
    # Validate positive round-trip identity and exact stable artifact hashes.
    for r in allcases.values():req(json.loads(json.dumps(r,allow_nan=False))==r,'JSON semantic round trip drift')
    paths=sorted([*list((ROOT/'Schemas/R0').glob('*.json')),ROOT/'Catalogue/R0/profiles.json',ROOT/'Catalogue/R0/README.md',ROOT/'Examples/Catalog/R0/specimens.json',*list((ROOT/'Examples/Catalog/R0/assets').glob('*'))])
    receipt={'status':'PASS_R0_SCHEMA_AND_REFERENCE_SEMANTICS_ONLY','profiles':len(PROFILES),'byKind':dict(sorted(Counter(p['kind'] for p in PROFILES.values()).items())),'families':len(families),'profileInputSchemas':len(PROFILES),'profileParameterSchemas':len(PROFILES),'schemaDocuments':len(SCHEMAS),'freeformNodeKinds':len(SCHEMAS[BASE+'freeform']['$defs']['node']['allOf']),'freeformPositiveNodeKinds':sorted(node_kinds),'validSpecimens':len(allcases),'negativeCases':negative,'rendererRuns':0,'importerRuns':0,'platformQualificationRuns':0,'styleTokenResolutionRuns':0,'assetRenderingRuns':0,'assetBindings':len(BINDINGS),'sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}}
    out=json.dumps(receipt,indent=2,ensure_ascii=False)+'\n';path=ROOT/'Reports/R0/validation.json'
    if args.write_receipt:path.write_text(out,encoding='utf-8')
    else:req(path.read_text(encoding='utf-8')==out,'receipt drift; regenerate via --write-receipt')
    print(receipt['status'],f"profiles={len(PROFILES)} specimens={len(allcases)} negatives={len(negative)}")
if __name__=='__main__':main()
