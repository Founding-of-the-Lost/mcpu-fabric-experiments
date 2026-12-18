from pathlib import Path
import hashlib,json
r=Path(r'\\<NAS>\share\FPGA');v=r/'stream-control-v4';stage=Path(r'C:\Users\user\AppData\Local\Temp\mcpu-stream-v4')
a=r/'dirty-control-v3';b=r/'backups/before-stream-v4-20261026-222812/dirty-control-v3'
files=[p for p in a.rglob('*') if p.is_file()];assert len(files)==107
for p in files:assert hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256((b/p.relative_to(a)).read_bytes()).digest(),str(p)
for folder in ['rtl','host/src']:
 for p in (v/folder).rglob('*'):
  if p.is_file():assert p.read_bytes()==(stage/p.relative_to(v)).read_bytes(),str(p)
assert (v/'tests/tb_bank.sv').read_bytes()==(stage/'tests/tb_bank_clock.sv').read_bytes()
print('BACKUP107_SOURCE_STAGE_AND_CLOCK_TESTBENCH_PASS')
(v/'artifacts/preservation-audit.json').write_text(json.dumps(dict(prior_files=107,backup=str(b),sha256_all_equal=True,rtl_and_host_stage_equal=True,clock_testbench_equal=True),indent=2)+'\n')