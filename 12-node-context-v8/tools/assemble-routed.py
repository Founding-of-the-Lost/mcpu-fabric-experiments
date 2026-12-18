from pathlib import Path
import subprocess,json,hashlib,shutil
r=Path('/opt/mcpu-context-v8-candidate11');d=r/'routes/fresh-seed3';a=r/'artifacts';tool='/root/.apio/packages/openxc7/bin/';db='/opt/mcpu-toolchain-source/prjxray-db/kintex7'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
flow=json.loads((a/'FRESH-ROUTE.json').read_text());assert flow['final_timing_pass'] and flow['returncode']==0 and not flow['timed_out']
for n,h in flow['inputs'].items():assert sha(r/n)==h,n
clocks=json.loads((d/'routing.json').read_text())['fmax'];assert clocks and all(x['constraint']>=50 and x['achieved']>=x['constraint'] for x in clocks.values())
carry=json.loads((a/'CARRY-CONSTANT-AUDIT.json').read_text());assert carry['verified'] and len(carry['unrouted_dontcare_pins'])==carry['expected_unrouted_dontcare_count'] and carry['route_log_sha256']==sha(d/'route.log')
shutil.copy2(d/'bank.fasm',r/'bank.fasm');shutil.copy2(d/'routing.json',r/'routing.json');shutil.copy2(d/'route.log',r/'logs/pnr.log')
with (r/'bank.frames').open('w') as out,(r/'logs/assembly.log').open('w') as err:
 subprocess.run([tool+'fasm2frames','--part','xc7k325tffg676-1','--db-root',db,str(r/'bank.fasm')],stdout=out,stderr=err,check=True)
with (r/'logs/assembly.log').open('a') as out:
 subprocess.run([tool+'xc7frames2bit','--part_file',db+'/xc7k325tffg676-1/part.yaml','--part_name','xc7k325tffg676-1','--frm_file',str(r/'bank.frames'),'--output_file',str(a/'mcpu_banked.bit')],stdout=out,stderr=subprocess.STDOUT,check=True)
with (r/'logs/bitread.log').open('w') as out:
 subprocess.run([tool+'bitread','--part_file',db+'/xc7k325tffg676-1/part.yaml','-o',str(r/'bank.bits'),'-z','-y',str(a/'mcpu_banked.bit')],stdout=out,stderr=subprocess.STDOUT,check=True)
files=['rtl/fabric_engine.v','rtl/mcpu_uart.v','rtl/bank_top.v','openxc7.xdc','bank.json','bank.fasm','routing.json','artifacts/mcpu_banked.bit']
(a/'BUILD-SHA256SUMS').write_text(''.join(sha(r/n)+'  '+n+'\n' for n in files));(a/'BITSTREAM-ASSEMBLY.json').write_text(json.dumps(dict(scope='Bitstream assembled from final50MHz-qualified route; not yet functional/programming acceptance',files={n:sha(r/n) for n in files},bitread_completed=True),indent=2))
print('C9_ROUTED_BITSTREAM_ASSEMBLED_AND_BITREAD_COMPLETE',sha(a/'mcpu_banked.bit'),flush=True)
