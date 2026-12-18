"""Final evidence gate and SHA256 inventory; offline, no device access."""
from pathlib import Path
import hashlib,json
R=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def logtext(name):
 data=(R/'logs'/name).read_bytes();return data.decode('utf-16' if data.startswith(b'\xff\xfe') else 'utf-8',errors='replace')
def marker(name,text):assert text in logtext(name),name
marker('physical-main.log','PHYSICAL_PASS commands=744');marker('physical-long.log','LONG_PHYSICAL_PASS commands=58')
for log in ['xsim-clock.log','simulation-clock.log']:
 marker(log,'ALL_BANK_FIXTURES_PASS commands=744 engine=743')
 assert logtext(log).count('ENGINE_CLOCK_PASS')==144,log
marker('bank_transport.log','ALL_BANK_TRANSPORT_PASS transactions=14')
marker('lanes.log','patterned_writes=131072 raw_read_checks=131072')
marker('rust-tests-final.log','7 passed; 0 failed')
marker('program-stream.log','End of startup status: HIGH')
s=json.loads((R/'artifacts/results.json').read_text());c=json.loads((R/'artifacts/cpu-comparison.json').read_text())
assert s['requests']==802 and s['normal_runs']==147 and s['matched_revision_cases']==87 and s['matched_dirty_enable_groups']==14
assert c['matched_cases']==24 and c['candidate_records']==135 and c['fpga_faster_cases']==0
route=json.loads((R/'artifacts/routing.json').read_text())
assert all(t['achieved']>=t['constraint']>=50 for t in route['fmax'].values())
for line in (R/'artifacts/BUILD-SHA256SUMS').read_text().splitlines():
 h,name=line.split(None,1);name=name.strip()
 if name.startswith('rtl/') or name=='openxc7.xdc' or name.endswith('.bit'):assert sha(R/name)==h,name
 else:
  import gzip
  data=gzip.decompress((R/'artifacts'/f'{name}.gz').read_bytes());assert hashlib.sha256(data).hexdigest()==h,name
assert sha(R/'artifacts/mcpu_banked.bit')==s['bitstream_sha256']
assert len((R/'tests/fixtures.txt').read_text().splitlines())==744
verification=dict(status='PASS',physical_requests=802,physical_runs=148,normal_runs=147,expected_faults=1,frames=1114,accepted_values=44633092,simulated_engine_commands=743,simulated_elapsed_clock_assertions_per_simulator=144,rtl_sha256={p.name:sha(p) for p in (R/'rtl').glob('*.v')},bitstream_sha256=s['bitstream_sha256'],host_exe_sha256=sha(R/'artifacts/mcpu-banked-check.exe'),fixtures_sha256=sha(R/'tests/fixtures.txt'),timing=route['fmax'],scope='Finite physical and simulation evidence, not exhaustive formal proof; nominal 50MHz, FPGA power unmeasured')
(R/'artifacts/VERIFIED.json').write_text(json.dumps(verification,indent=2)+'\n')
files=sorted(p for p in R.rglob('*') if p.is_file() and p.name!='FILE-SHA256SUMS.txt')
(R/'artifacts/FILE-SHA256SUMS.txt').write_text(''.join(f'{sha(p)}  {p.relative_to(R).as_posix()}\n' for p in files))
print('FINAL_EVIDENCE_AND_INVENTORY_PASS',len(files),'files')