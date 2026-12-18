"""Independent deque oracle; parameter/seed sweep, no physical hardware access."""
from pathlib import Path
from collections import deque
import random, subprocess, json, hashlib
R=Path(__file__).resolve().parents[1]
B=Path('/root/.apio/packages/oss-cad-suite/bin')
template=(R/'tests/tb_notification.sv').read_text()
results=[]
for depth in [2,4,8,16,32,64]:
 for seed in [1,0x4d435055,0xdeadbeef]:
  rng=random.Random(seed);q=deque();pending=None;rows=[];accepted=delivered=discarded=0
  def step(reset,valid,payload,ready):
   global accepted,delivered,discarded
   count=0 if reset else len(q)
   ir=not reset and (len(q)<depth or bool(q) and ready)
   ov=not reset and (bool(q) or valid)
   word=(0x80000000|(q[0] if q else payload)) if ov else 0
   rows.append(f'{int(reset)} {int(valid)} {payload&65535:x} {(payload>>16)&255:x} {(payload>>24)&127:x} {int(ready)} {int(ir)} {int(ov)} {word:x} {count}\n')
   if reset:discarded+=len(q);q.clear()
   else:
    stored=bool(q)
    if ov and ready:
     delivered+=1
     if stored:q.popleft()
    if valid and ir:
     accepted+=1
     if stored or not ready:q.append(payload)
   assert len(q)<=depth
   return ir
  step(True,False,0,False)
  for i in range(depth):step(False,True,i,False)
  for i in range(2*depth):step(False,True,depth+i,True)
  for i in range(depth+1):step(False,False,0,True)
  for i in range(20000):
   reset=i%997==0
   if reset:pending=None
   elif pending is None and rng.random()<.77:pending=rng.getrandbits(31)
   ready=(i%113>=37) and rng.random()<.71
   if step(reset,pending is not None,pending or 0,ready):pending=None
  if pending is not None:
   assert step(False,True,pending,True)
  while q:step(False,False,0,True)
  assert accepted==delivered+discarded
  d=R/'tests'/'sweep'/f'd{depth}-s{seed}';d.mkdir(parents=True,exist_ok=True)
  (d/'notification-vectors.txt').write_text(''.join(rows))
  aw=depth.bit_length()-1
  tb=template.replace('wire[4:0]queued',f'wire[{aw}:0]queued').replace('attention_fifo32 dut(',f'attention_fifo32 #(.DEPTH({depth})) dut(').replace('ec[4:0]',f'ec[{aw}:0]')
  (d/'tb.sv').write_text(tb)
  subprocess.run([str(B/'iverilog'),'-g2012','-s','tb_notification','-o',str(d/'sim'),str(R/'rtl/attention_fifo32.v'),str(d/'tb.sv')],check=True,capture_output=True)
  p=subprocess.run([str(B/'vvp'),str(d/'sim')],cwd=d,capture_output=True,text=True,timeout=30)
  log=p.stdout+p.stderr
  (R/'logs'/f'sweep-d{depth}-s{seed}.log').write_text(log)
  marker=f'ALL_NOTIFICATION_FIFO_PASS cycles={len(rows)} accepted={accepted} delivered={delivered}'
  assert p.returncode==0 and marker in log and 'FATAL' not in log,log
  results.append(dict(depth=depth,seed=seed,cycles=len(rows),accepted=accepted,delivered=delivered,reset_discards=discarded,vector_sha256=hashlib.sha256(''.join(rows).encode()).hexdigest()))
  print(marker,depth,seed,flush=True)
(R/'artifacts/PARAMETER-SWEEP.json').write_text(json.dumps(dict(scope='Icarus simulation against independently generated deque vectors',source_sha256=hashlib.sha256((R/'rtl/attention_fifo32.v').read_bytes()).hexdigest(),cases=results),indent=2)+'\n')
print('ALL_18_PARAMETER_SWEEP_PASS',sum(x['cycles'] for x in results))
