from pathlib import Path
import hashlib,json,datetime
r=Path(r'\\<NAS>\share\FPGA')
s=Path(r'C:\Users\user\AppData\Local\Temp\mcpu-context-v8')
b=json.loads((s/'BACKUP.json').read_text());original=Path(b['source']);backup=Path(b['backup'])
files={str(p.relative_to(original)):p for p in original.rglob('*') if p.is_file()}
other={str(p.relative_to(backup)):p for p in backup.rglob('*') if p.is_file()}
assert files.keys()==other.keys() and len(files)==331
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
for name,p in files.items():assert sha(p)==sha(other[name]),name
assert sha(original/'artifacts/mcpu_banked.bit')==b['bitstream_sha256']
result={'verified_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'files_verified':len(files),'backup':str(backup),'original':str(original),'all_files_identical':True,'bitstream_sha256':b['bitstream_sha256']}
(s/'artifacts/V7-PRESERVATION-VERIFIED.json').write_text(json.dumps(result,indent=2)+'\n')
print('V7_ORIGINAL_AND_BACKUP_331_FILES_IDENTICAL')