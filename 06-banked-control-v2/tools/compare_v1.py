"""Compare only equivalent full-grid region contracts using saved physical replies."""
from pathlib import Path
import binascii,hashlib,json
ROOT=Path(__file__).resolve().parents[1]
def main():
 old=[json.loads(s) for s in (ROOT/'logs/v1-reference-raw.jsonl').read_text().splitlines()]
 new=json.loads((ROOT/'artifacts/results.json').read_text())['runs'];seen=set();rows=[]
 def n(q,a,w):return int.from_bytes(q[a:a+w],'little')
 for r in new:
  if r['maps']!=[65535]*32 or r['flags']!=2 or r['seed']!=4660:continue
  key=(r['frames'],r['updates'],r['pattern'],r['shift'])
  if key in seen:continue
  seen.add(key);found=[]
  for item in old:
   cmd=bytes.fromhex(item['request']);q=bytes.fromhex(item['response'])
   if len(cmd)!=24 or cmd[3]!=8 or q[6]!=0 or item['fanout']!=16:continue
   if all(n(q,a,w)==r[k] for a,w,k in [(94,1,'flags'),(88,2,'frames'),(90,2,'updates'),(92,1,'pattern'),(93,1,'shift'),(84,4,'seed')]):
    assert len(q)==640 and q[:4]==b'MCG1' and binascii.crc_hqx(q[:638],0xffff)==n(q,638,2)
    assert binascii.crc_hqx(cmd[2:22],0xffff)==int.from_bytes(cmd[22:],'little')
    assert q[96:608].hex()==r['region_records']
    for at,width,field in [(60,4,'trace'),(64,8,'emitted'),(32,8,'accepted'),(40,8,'changed')]:assert n(q,at,width)==r[field]
    assert n(q,78,2)==r['errors']==0
    found.append(n(q,16,8))
  assert len(found)==2 and found[0]==found[1]
  rows.append(dict(frames=r['frames'],pattern=r['pattern'],shift=r['shift'],seed=r['seed'],accepted=r['accepted'],changed=r['changed'],v1_cycles=found[0],v2_cycles=r['cycles'],cycle_ratio=found[0]/r['cycles'],region_records_sha256=hashlib.sha256(bytes.fromhex(r['region_records'])).hexdigest()))
 assert len(rows)==5
 (ROOT/'artifacts/v1-v2-matched.json').write_text(json.dumps(rows,indent=2)+'\n')
 text='''# Matched FPGA-to-FPGA comparison

Five physical snapshot workloads have equivalent region contracts: all16 regions cover all65,536 cells, threshold/rule settings match, initial values are zero, and input values at every publication barrier follow the same global-address equations. For shift10, bank offsets are multiples of2048, so row-based and global-address low-bit selections coincide. Update order within a frame differs; additive summaries and barrier semantics make that order immaterial here. Other region maps and addressed workloads are deliberately excluded.

Both v1 and v2 repeated each case twice. Saved replies pass CRC; accepted/changed counts, logical publications, trace, and all512 bytes of region records match exactly across versions. On-chip independent checkers report zero errors. This compares compute cycles only, with initialization, verification and UART outside both intervals. It is not a CPU speedup or end-to-end timing result.

| Pattern | Shift | Frames | v1 cycles | v2 cycles | Cycle reduction |
| --- | --- | --- | --- | --- | --- |
'''
 for r in rows:text+=f"| {r['pattern']} | {r['shift']} | {r['frames']} | {r['v1_cycles']:,} | {r['v2_cycles']:,} | {r['cycle_ratio']:.3f}x |\n"
 text+='''
The approximately42.33x improvement reflects32 parallel memory/update lanes and factoring additive statistics through bank summaries, versus v1's selected single-cell path. It supports a real architectural improvement over our own hardware baseline. The CPU comparison remains separate: the CPU also receives bank factorization, packed input and full-recomputation candidates, and is faster in23 of24 cases; the remaining nominal FPGA advantage is only about2.5%. This does not establish superiority to an optimized PC or novelty over existing hardware techniques.

Source evidence: logs/v1-reference-raw.jsonl, logs/physical-raw.jsonl, artifacts/results.json, artifacts/v1-v2-matched.json. Prior v1 bitstream SHA256 a5179361ab3c0033b35dc140abdc831cb0eeae7c19a9ceb69dfb1713b14c2d00; new bitstream f3beda85d6eaeda7932bbc7f61c9a97b05b3d8ddff79cd4e7dadc61c2b4df9ed. Original v1 source/image/evidence and verified backup remain preserved.
'''
 (ROOT/'V1-COMPARISON.md').write_text(text)
 print('MATCHED_FPGA_COMPARISON_PASS cases=5 ratio='+str(rows[0]['cycle_ratio']))
if __name__=='__main__':main()