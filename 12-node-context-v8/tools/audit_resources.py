"""Mapped-netlist/clock/port audit, not a power measurement."""
from pathlib import Path
import os
from collections import Counter
import json,re
r=Path(os.environ.get('MCPU_BUILD_ROOT','/opt/mcpu-context-v8'));m=json.load(open(r/'bank.json'))['modules']['bank_top'];c=Counter(x['type'] for x in m['cells'].values())
assert set(m['ports'])=={'clk50','uart_rx','uart_tx'}
assert not any('LATCH' in k.upper() for k in c)
assert c['RAMB36E1']==32 and c['BUFG']==1
clock=next(x['connections']['O'] for x in m['cells'].values() if x['type']=='BUFG')
assert all(x['connections']['C']==clock for x in m['cells'].values() if x['type'] in ['FDRE','FDSE','FDCE','FDPE'])
ram=[]
for name,x in m['cells'].items():
 if x['type']=='RAMB36E1':
  assert x['connections']['CLKARDCLK']==clock and x['connections']['CLKBWRCLK']==clock
  assert int(x['parameters']['READ_WIDTH_B'],2)==18
  assert isinstance(x['connections']['ENBWREN'][0],int)
  ram.append(dict(cell=name,read_enable=x['connections']['ENBWREN']))
fd={x['connections']['Q'][0]:x for x in m['cells'].values() if x['type'] in ['FDRE','FDSE']}
candidates=[]
for i in range(16):
 bits=m['netnames'][f'engine.candidate[{i}]']['bits'];assert len(bits)==32
 assert all(b in fd and isinstance(fd[b]['connections']['CE'][0],int) for b in bits)
 candidates.append(dict(node=i,register_bits=32,dynamic_capture_enables=True))
warnings=[x for x in (r/'logs/pnr.log').read_text().splitlines() if 'Warning:' in x]
unknown=[x for x in warnings if not re.search(r'Warning: Port .* has no connections$',x)]
assert not unknown,unknown[:10]
result=dict(primitives=dict(c),registers=sum(c[k] for k in ['FDRE','FDSE','FDCE','FDPE']),luts=sum(v for k,v in c.items() if k.startswith('LUT')),ram_read_ports=ram,node_candidate_enables=candidates,clock_domains=1,ports=list(m['ports']),routing_warnings=len(warnings),unclassified_warnings=unknown,scope='Mapped counts and enables only; not routed slice occupancy or watts')
(r/'artifacts/resource-audit.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({k:v for k,v in result.items() if k not in ['ram_read_ports','node_candidate_enables']},indent=2));print('ALL_CLOCK_PORT_MEMORY_NODE_ENABLE_GATES_PASS')