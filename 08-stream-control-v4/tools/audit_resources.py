from collections import Counter
from pathlib import Path
import hashlib,json
root=Path('/opt/mcpu-stream-v4-verify')
new=json.load(open(root/'bank.json'))['modules']['bank_top'];old=json.load(open('/opt/mcpu-dirty-v3-dispatch-fixed/bank.json'))['modules']['bank_top']
resources={}
for label,m in [('dirty_v3',old),('stream_v4',new)]:
 c=Counter(v['type'] for v in m['cells'].values())
 resources[label]=dict(registers=sum(v for k,v in c.items() if k in ('FDRE','FDSE','FDCE','FDPE')),luts=sum(v for k,v in c.items() if k.startswith('LUT')),carry4=c['CARRY4'],dsp=c['DSP48E1'],bram36=c['RAMB36E1'],bufg=c['BUFG'])
ports=[]
for name,c in new['cells'].items():
 if c['type']!='RAMB36E1':continue
 assert int(c['parameters']['READ_WIDTH_B'],2)==18
 en=c['connections']['ENBWREN'];assert len(en)==1 and isinstance(en[0],int)
 aliases=[n for n,v in new['netnames'].items() if v['bits']==en]
 assert any(n.endswith('.lane.read_enable') for n in aliases)
 ports.append(dict(cell=name,read_width=18,read_enable_aliases=aliases,write_enable_port_clock_enable=c['connections']['ENARDEN']))
assert len(ports)==32 and resources['stream_v4']['bufg']==1
result=dict(resources=resources,read_ports=ports,scope='mapped primitive enables and resource counts; not power measurements')
(root/'artifacts/enable-resource-audit.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(resources,indent=2));print('ALL32_MAPPED_READ_ENABLES_PASS')