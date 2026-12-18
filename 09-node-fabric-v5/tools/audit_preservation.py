from pathlib import Path
import hashlib,json
r=Path(r'\\<NAS>\share\FPGA');a=r/'stream-control-v4';b=r/'backups/before-node-v5-20261027-004129/stream-control-v4';files=[p for p in a.rglob('*') if p.is_file()];assert len(files)==90
for p in files:assert hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256((b/p.relative_to(a)).read_bytes()).digest(),str(p)
v=r/'node-fabric-v5';(v/'artifacts/preservation-audit.json').write_text(json.dumps(dict(prior_version='stream-control-v4',files=90,all_sha256_equal=True,backup=str(b)),indent=2)+'\n');print('ALL90_PRIOR_FILES_UNCHANGED')