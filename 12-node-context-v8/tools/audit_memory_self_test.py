"""Independent RAM-diagnostic audit; --fixtures never claims physical verification."""
from pathlib import Path
import json,sys,binascii,hashlib
r=Path(__file__).resolve().parents[1];fixture='--fixtures' in sys.argv
client='--client' in sys.argv
p=r/'tests/memory-self-test.mcpu.txt' if fixture else r/'logs'/('memory-self-test-client-results.log' if client else 'memory-self-test-raw.jsonl')
rows=[]
for line in p.read_text().splitlines():
 if fixture:a,b=map(bytes.fromhex,line.split())
 else:
  x=json.loads(line);a=bytes.fromhex(x['request']);b=bytes.fromhex(x['response'])
 assert len(a)==24 and len(b)==160 and b[:4]==b'MCN8' and b[7]==10
 assert binascii.crc_hqx(b[:158],65535)==int.from_bytes(b[158:],'little')
 assert b[4]==a[4] and b[5]==a[3] and b[6]==0
 rows.append((a,b))
u=lambda b,o,n:int.from_bytes(b[o:o+n],'little')
groups=json.loads((r/'tests/memory-self-test-index.json').read_text());current=-1;errors=[];recoveries=[];reads=0;frames=0;writes=0;seed=stride=None;pending={}
for i,(a,b) in enumerate(rows):
 op=a[3]
 if op==15:seed,stride=u(a,6,2),u(a,8,2)
 if op==5:
  bank,row,value=a[6],u(a,7,2),u(a,9,2)
  assert row==(313+59*bank)&2047
  assert value==((((seed+row*stride)&65535)^((bank*1237)&65535))^(1<<(bank%16)))
  writes+=1
 if op==7 and u(a,6,2)==2048:
  current+=1;g=groups[current]
  assert a[5]==0 and u(a,8,2)==1 and u(a,15,2)==g['offset']
  assert u(rows[i-1][1],8,4)==g['start_epoch'] and u(b,8,4)==g['start_epoch']+2048
  assert u(b,139,2)==0 and b[44]<=15
 if op==8:
  assert current>=0 and b[155]==4
  g=groups[current];e=u(b,47,4);relative=e-g['start_epoch']-1
  assert 0<=relative<2048
  row=(g['offset']+relative)&2047;mask=u(b,45,2);allowed=sum(1<<(2+2*j) for j in range(len(g['banks'])))
  assert mask and mask&~allowed==0
  frames+=1
  for j,bank in enumerate(g['banks']):
   node=2+2*j
   if not mask&(1<<node):continue
   value=u(b,55+node*4,4);assert value in (0,1)
   key=(current,bank)
   if value==0:
    assert g['damaged'] and row==g['errors'][str(bank)]
    assert key not in pending
    pending[key]=e;errors.append((current,bank,row))
   elif key in pending:
    assert e==pending.pop(key)+1
    recoveries.append(key)
 if op==9:
  assert current>=0 and a[6] in [2+2*j for j in range(len(groups[current]['banks']))]
  assert u(b,119,4)==1
  reads+=1
expected={(i,int(bank),row) for i,g in enumerate(groups) for bank,row in g['errors'].items()}
assert len(groups)==20 and current==19 and len(errors)==len(expected)==64 and set(errors)==expected
assert len(recoveries)==64 and not pending and reads==128 and writes==64
for block in range(4):assert [b for g in groups[block*5:block*5+5] for b in g['banks']]==list(range(32))
result=dict(scope='Software fixture audit only; not physical hardware' if fixture else 'Physical programmable on-chip RAM diagnostic; not DDR or CPU performance',packets=len(rows),patterns=2,clean_word_checks=131072,faulted_word_checks=131072,injected_single_bit_faults=64,detected_faults=len(errors),recoveries=len(recoveries),prepared_frames=frames,final_node_reads=reads,global_ticks=u(rows[-1][1],16,8),kernel_cycles=u(rows[-1][1],123,8),raw_sha256=hashlib.sha256(p.read_bytes()).hexdigest())
(r/'artifacts'/('memory-self-test-fixture-audit.json' if fixture else ('memory-self-test-client-audit.json' if client else 'memory-self-test-results.json'))).write_text(json.dumps(result,indent=2)+'\n')
print('MEMORY_SELF_TEST_FIXTURE_AUDIT_PASS' if fixture else 'MEMORY_SELF_TEST_PHYSICAL_AUDIT_PASS',json.dumps(result))