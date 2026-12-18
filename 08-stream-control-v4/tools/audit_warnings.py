import json,re
from pathlib import Path
p=Path('/opt/mcpu-stream-v4-verify')
s=(p/'logs/routing.log').read_text();warnings=[x for x in s.splitlines() if 'Warning:' in x]
other=[x for x in warnings if not re.search(r'Warning: Port .* has no connections$',x)]
print('warnings',len(warnings),'unclassified',len(other));print('\n'.join(other[:20]))
assert len(warnings)==6305 and not other
m=json.load(open(p/'bank.json'))['modules']['bank_top'];print('ports',m['ports'])
assert set(m['ports'])=={'clk50','uart_rx','uart_tx'}
(p/'artifacts/warning-audit.json').write_text(json.dumps(dict(warnings=len(warnings),unclassified=other,classification='unused primitive outputs; functional correctness established separately',ports=list(m['ports'])),indent=2)+'\n')