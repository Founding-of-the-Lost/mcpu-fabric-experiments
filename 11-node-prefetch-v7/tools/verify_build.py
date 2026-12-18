"""Source-bound v7 predeployment gate. No device access."""
from pathlib import Path
import binascii,gzip,hashlib,json
R=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def log(name):
 b=(R/'logs'/name).read_bytes();return b.decode('utf-16' if b.startswith(b'\xff\xfe') else 'utf-8',errors='replace')
def require(name,marker):assert marker in log(name),(name,marker)
for name,marker in [('test-nodes.log','ALL_NODE_FIXTURES_PASS commands=1599'),('test-legacy.log','ALL_LEGACY_PASS commands=1599'),('test-bounded.log','ALL_BOUNDED_BENCHMARK_PASS commands=6028'),('test-safety.log','ALL_SAFETY_PASS commands=113'),('test-transport.log','ALL_NODE_UART_PASS transactions=33'),('test-memory.log','initial_clear_reads=65536 patterned_writes=131072 patterned_reads=131072'),('test-stress.log','ALL_NODE_STRESS_PASS commands=263'),('test-routing.log','ALL_ROUTING_SWEEP_PASS commands=4042'),('test-resume.log','ALL_RESUME_PASS commands=316'),('xsim-nodes.log','ALL_NODE_FIXTURES_PASS commands=1599'),('xsim-legacy.log','ALL_LEGACY_PASS commands=1599'),('xsim-benchmark.log','ALL_BENCHMARK_PASS commands=6028'),('xsim-safety.log','ALL_SAFETY_PASS commands=113'),('rust-tests.log','14 passed; 0 failed')]:require(name,marker)
for fixture,logs,count in [('fixtures.txt',['test-nodes.log','xsim-nodes.log'],1599),('legacy-fixtures.txt',['test-legacy.log','xsim-legacy.log'],1599),('benchmark-fixtures.txt',['xsim-benchmark.log'],6028),('bounded-benchmark.txt',['test-bounded.log'],6028),('speed-safety.mcpu.txt',['test-safety.log','xsim-safety.log'],113)]:
 lines=(R/'tests'/fixture).read_text().splitlines();assert len(lines)==count;engine=ticks=0
 for line in lines:
  p=bytes.fromhex(line.split()[0]);ok=p[2]==9 and binascii.crc_hqx(p[2:22],65535)==int.from_bytes(p[22:24],'little');engine+=ok;ticks+=bool(ok and p[3]==7)
 for name in logs:assert log(name).count('TICK_CLOCK_PASS')==ticks,(fixture,name,ticks)
route=json.loads((R/'artifacts/routing.json').read_text());assert all(t['achieved']>=t['constraint']>=50 for t in route['fmax'].values());assert '\x00'not in log('pnr.log');require('pnr.log','Report written to routing.json.')
mut=json.loads((R/'artifacts/mutation-audit.json').read_text());assert len(mut)==6 and all(x['detected'] for x in mut)
audit=json.loads((R/'artifacts/resource-audit.json').read_text());assert audit['clock_domains']==1 and not audit['unclassified_warnings']
for line in (R/'artifacts/BUILD-SHA256SUMS').read_text().splitlines():
 h,name=line.split(None,1);name=name.strip()
 if name.startswith('rtl/')or name=='openxc7.xdc'or name.endswith('.bit'):assert sha(R/name)==h,name
 else:assert hashlib.sha256(gzip.decompress((R/'artifacts'/f'{name}.gz').read_bytes())).hexdigest()==h,name
for name in ['test-prefetch.log','xsim-prefetch.log']:
 require(name,'ALL_PREFETCH_DIFFERENTIAL_PASS commands=4312 runs=18 reads=569 fast=2346 baseline=3484')
for name in ['test-prefetch_stress.log','xsim-prefetch_stress.log']:
 require(name,'ALL_PREFETCH_STRESS_PASS commands=268')
for name in ['test-prefetch_stop.log','xsim-prefetch_stop.log']:
 require(name,'ALL_PREFETCH_STOP_SAFETY_PASS')
mutpref=json.loads((R/'artifacts/prefetch-mutation-audit.json').read_text());assert len(mutpref)==6 and all(x['detected']for x in mutpref)
result=dict(status='PREPROGRAM_PASS',timing=route['fmax'],unsafe_mutations_detected=6,bitstream_sha256=sha(R/'artifacts/mcpu_banked.bit'),host_sha256=sha(R/'artifacts/mcpu-node-fabric.exe'),client_sha256=sha(R/'artifacts/lossless.exe'),host_source_sha256={str(p.relative_to(R)):sha(p)for p in(R/'host').rglob('*.rs')},fixture_sha256={p.name:sha(p)for p in(R/'tests').glob('*.txt')if p.name!='dfx_runtime.txt'},prefetch_mutations_detected=6,rtl_sha256={p.name:sha(p)for p in(R/'rtl').glob('*.v')},scope='Simulation/timing/source binding only; physical measurements recorded separately')
(R/'artifacts/PREPROGRAM-VERIFIED.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result,indent=2))