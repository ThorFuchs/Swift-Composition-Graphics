#!/usr/bin/env python3
"""Stable cross-language witness mutations; aligned with CP-R0's 29 negative receipts."""
import argparse,copy,json,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
source=json.loads((root/'Examples/Catalog/R0/specimens.json').read_text()); allcases={s['id']:s['request'] for s in source['specimens']};negative=[]
def case(name,tier='simple'):return copy.deepcopy(allcases['composition.'+name+'.'+tier])
def reject(name,r,expected):negative.append({'id':name,'stage':'schema' if expected=='schema' else 'semantic','request':r})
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
negative.append({'id':'duplicate-json-member','stage':'decoding','raw':'{"value":1,"value":2}'})
ref=json.loads((root/'Reports/R0/validation.json').read_text());assert {n['id'] for n in negative}=={n['id'] for n in ref['negativeCases']}; assert len(negative)==29
p=root/'Tests/CompositionCoreTests/Fixtures/negative.json';b=(json.dumps(negative,indent=2,ensure_ascii=False)+'\n').encode();a=argparse.ArgumentParser();a.add_argument('--check',action='store_true');args=a.parse_args()
if args.check:assert p.read_bytes()==b,'negative corpus drift'
else:p.write_bytes(b)
print('CP01 negative witnesses',len(negative))
