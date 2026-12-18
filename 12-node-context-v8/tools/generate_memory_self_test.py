from pathlib import Path
import json
s=Path(r'C:\Users\user\AppData\Local\Temp\mcpu-context-v8');lines=['# Programmable RAM check: address patterns, comparator transitions, injected faults.','reset'];epoch=0;groups=[]
for pattern,(seed,stride,invert) in enumerate([(0,1,0),(65535,65535,65535)]):
 lines.append(f'fill {seed} {stride}')
 for damaged in (False,True):
  errors={bank:(313+59*bank)&2047 for bank in range(32)} if damaged else {}
  for bank,row in errors.items():
   value=((seed+row*stride)&65535)^((bank*1237)&65535)
   lines.append(f'memory {bank} {row} {value^(1<<(bank%16))}')
  for base in range(0,32,7):
   banks=list(range(base,min(base+7,32)));nodes=[(0,11,49,48,5,0xffffffff,2047)]
   for j,bank in enumerate(banks):
    a=1+2*j;c=a+1;constant=invert^((bank*1237)&65535)
    nodes.extend([(a,4,32,48,5,0xffffffff,constant),(c,8,bank,32+a,7,0xffffffff,0)])
   used={x[0] for x in nodes}
   nodes.extend((i,1,48,48,0,0xffffffff,0) for i in range(16) if i not in used)
   for node in nodes:lines.append('node '+' '.join(map(str,node)))
   lines.extend(['commit','runpart 2 2 1 0 0 0']);epoch+=2
   offset=(epoch-1)&2047
   groups.append(dict(pattern=pattern,damaged=damaged,banks=banks,start_epoch=epoch,offset=offset,errors={str(b):errors[b] for b in banks if b in errors}))
   lines.extend([f'runpart 2048 0 1 0 0 {offset}','drain'])
   epoch+=2048
   for j in range(len(banks)):lines.append(f'readnode {2+2*j}')
   lines.append('query')
(s/'examples/memory-self-test.mcpu').write_text('\n'.join(lines)+'\n',newline='\n')
(s/'tests/memory-self-test-index.json').write_text(json.dumps(groups,indent=2)+'\n',newline='\n')
assert len(groups)==20 and sum(len(x['banks'])*2048 for x in groups)==262144
print('MEMORY_DIAGNOSTIC_GENERATED groups=20 word_checks=262144 injected_faults=64')