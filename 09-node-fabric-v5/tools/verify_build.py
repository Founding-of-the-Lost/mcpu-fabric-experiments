"""Offline release/programming evidence gate; no hardware access."""
from pathlib import Path
import binascii,gzip,hashlib,json
R=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(name):
 b=(R/'logs'/name).read_bytes();return b.decode('utf-16' if b.startswith(b'\xff\xfe') else 'utf-8',errors='replace')
def marker(name,text):assert text in read(name),(name,text)
def main():
 marker('simulation.log','ALL_NODE_FIXTURES_PASS commands=1598');marker('xsim.log','ALL_NODE_FIXTURES_PASS commands=1598')
 marker('test-transport.log','ALL_NODE_UART_PASS transactions=33 timeout_recovery=1')
 marker('test-memory.log','initial_clear_reads=65536 patterned_writes=131072 patterned_reads=131072')
 marker('test-stress.log','ALL_NODE_STRESS_PASS commands=263');marker('xsim-stress.log','ALL_NODE_STRESS_PASS commands=263')
 marker('test-routing.log','ALL_ROUTING_SWEEP_PASS commands=4042');marker('test-resume.log','ALL_RESUME_PASS commands=316')
 marker('rust-tests.log','10 passed; 0 failed')
 fixtures=(R/'tests/fixtures.txt').read_text().splitlines();assert len(fixtures)==1598
 ticks=0;engine=0
 for line in fixtures:
  p=bytes.fromhex(line.split()[0]);ok=p[2]==8 and binascii.crc_hqx(p[2:22],65535)==int.from_bytes(p[22:24],'little')
  engine+=ok;ticks+=bool(ok and p[3]==7)
 assert engine==1596
 for log in ['simulation.log','xsim.log']:assert read(log).count('TICK_CLOCK_PASS')==ticks,(log,ticks)
 route=json.loads((R/'artifacts/routing.json').read_text());assert route['fmax']
 assert all(t['achieved']>=t['constraint']>=50 for t in route['fmax'].values())
 assert '\x00' not in read('pnr.log') and 'TICK_CLOCK_PASS' not in read('pnr.log')
 marker('pnr.log','Report written to routing.json.')
 mutations=json.loads((R/'artifacts/mutation-audit.json').read_text());assert len(mutations)==3 and all(m['detected'] for m in mutations)
 resources=json.loads((R/'artifacts/resource-audit.json').read_text());assert resources['clock_domains']==1 and not resources['unclassified_warnings']
 for line in (R/'artifacts/BUILD-SHA256SUMS').read_text().splitlines():
  h,name=line.split(None,1);name=name.strip()
  if name.startswith('rtl/') or name=='openxc7.xdc' or name.endswith('.bit'):assert sha(R/name)==h,name
  else:assert hashlib.sha256(gzip.decompress((R/'artifacts'/f'{name}.gz').read_bytes())).hexdigest()==h,name
 result=dict(status='PREPROGRAM_PASS',engine_transactions=engine,fixtures=len(fixtures),tick_clock_assertions_per_simulator=ticks,timing=route['fmax'],bitstream_sha256=sha(R/'artifacts/mcpu_banked.bit'),host_sha256=sha(R/'artifacts/mcpu-node-fabric.exe'),client_example_sha256=sha(R/'artifacts/lossless.exe'),source_sha256={p.name:sha(p) for p in (R/'rtl').glob('*.v')},scope='Finite simulation/toolchain evidence. Physical results recorded separately. No FPGA power measurement.')
 (R/'artifacts/PREPROGRAM-VERIFIED.json').write_text(json.dumps(result,indent=2)+'\n')
 print(json.dumps(result,indent=2))
if __name__=='__main__':main()