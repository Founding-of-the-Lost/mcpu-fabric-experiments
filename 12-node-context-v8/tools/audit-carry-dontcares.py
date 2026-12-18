from pathlib import Path
import json,re,hashlib,itertools
r=Path('/opt/mcpu-context-v8-candidate11');text=(r/'routes/fresh-seed3/route.log').read_text();m=next(iter(json.loads((r/'placed.json').read_text())['modules'].values()))
pins=sorted(set(re.findall(r'HOLDOUT: (.+?)\.(DI[0-3]) \(bel',text)));vcc=m['netnames']['$PACKER_VCC_NET']['bits'][0];gnd=m['netnames']['$PACKER_GND_NET']['bits'][0]
drivers={}
for name,c in m['cells'].items():
 for port,d in c['port_directions'].items():
  if d=='output':
   for b in c['connections'][port]:drivers[b]=(name,c)
cache={vcc:1,gnd:0,'0':0,'1':1};evidence={}
def constant(bit,seen=frozenset()):
 if bit in cache:return cache[bit]
 if bit in seen or bit not in drivers:return None
 name,c=drivers[bit];kind=c.get('attributes',{}).get('X_ORIG_TYPE','')
 if c['type']!='SLICE_LUTX' or not re.fullmatch('LUT[1-6]',kind):return None
 n=int(kind[-1]);values=[]
 for i in range(n):
  ports=[p for p in c['connections'] if c['attributes'].get('X_ORIG_PORT_'+p)=='I'+str(i)]
  if len(ports)!=1:return None
  bits=c['connections'][ports[0]]
  if len(bits)!=1:return None
  values.append(constant(bits[0],seen|{bit}))
 truth=int(c['parameters']['INIT'],2);unknown=[i for i,v in enumerate(values) if v is None];out=set()
 for choices in itertools.product([0,1],repeat=len(unknown)):
  a=values[:]
  for i,v in zip(unknown,choices):a[i]=v
  out.add((truth>>sum(v<<i for i,v in enumerate(a)))&1)
 if len(out)!=1:return None
 cache[bit]=out.pop();evidence[str(bit)]=dict(driver=name,original_type=kind,init=truth,inputs=values,constant=cache[bit]);return cache[bit]
records=[]
for name,port in pins:
 c=m['cells'][name];select='S'+port[-1];bits=c['connections'][select];assert len(bits)==1
 assert constant(bits[0])==1,(name,port,bits)
 records.append(dict(cell=name,ignored_input=port,selection_pin=select,selection_proven_one=True))
expected=int(re.search(r"(\d+) don't-care CARRY4 DI pin",text)[1]);assert len(records)==expected
assert re.search(r'\$PACKER_GND_NET: (\d+)/\1 sinks bridged \(0 holdouts',text)
assert re.search(r'\$PACKER_VCC_NET: (\d+)/\1 sinks bridged \(0 holdouts',text)
result=dict(scope='Packed-netlist constant propagation through local LUT buffers proves each CARRY4 S=1, so CO=S?CI:DI ignores unrouted DI. Required final constant sinks all bridged. Not whole-bitstream equivalence.',verified=True,unrouted_dontcare_pins=records,constant_proof=evidence,expected_unrouted_dontcare_count=expected,local_constant_luts_added=int(re.search(r'Constant holdouts: (\d+) local constant LUT',text)[1]),route_log_sha256=hashlib.sha256((r/'routes/fresh-seed3/route.log').read_bytes()).hexdigest(),placed_json_sha256=hashlib.sha256((r/'placed.json').read_bytes()).hexdigest())
(r/'artifacts/CARRY-CONSTANT-AUDIT.json').write_text(json.dumps(result,indent=2)+'\n');print('ALL20_CARRY_DONTCARE_PINS_AND_REQUIRED_CONSTANT_ROUTES_VERIFIED')
