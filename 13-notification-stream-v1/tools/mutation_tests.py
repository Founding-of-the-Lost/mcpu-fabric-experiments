from pathlib import Path
import subprocess,json
r=Path('/opt/mcpu-notification-stream-v1');s=(r/'rtl/attention_fifo32.v').read_text();d=r/'tests/mutants';d.mkdir(exist_ok=True)
variants={
'no_valid_bit':("{1'b1,(stored?memory[rd]:payload)}","{1'b0,(stored?memory[rd]:payload)}"),
'delayed_empty_handoff':('assign out_valid=!reset&&(stored||in_valid);','assign out_valid=!reset&&stored;'),
'overwrite_full_queue':('assign in_ready=!reset&&((count<DEPTH)||(stored&&out_ready));','assign in_ready=!reset;'),
'reject_full_replacement':('assign in_ready=!reset&&((count<DEPTH)||(stored&&out_ready));','assign in_ready=!reset&&(count<DEPTH);'),
'pop_while_stalled':('wire pop_stored=!reset&&stored&&out_ready;','wire pop_stored=!reset&&stored;'),
'ignore_retained_word':('(stored?memory[rd]:payload)','payload'),
}
results=[]
for name,(old,new) in variants.items():
 assert s.count(old)==1,(name,s.count(old));p=d/(name+'.v');p.write_text(s.replace(old,new))
 subprocess.run(['/root/.apio/packages/oss-cad-suite/bin/iverilog','-g2012','-s','tb_notification','-o',str(d/name),str(p),str(r/'tests/tb_notification.sv')],check=True,capture_output=True)
 run=subprocess.run(['/root/.apio/packages/oss-cad-suite/bin/vvp',str(d/name)],cwd=r/'tests',capture_output=True,text=True,timeout=30)
 out=run.stdout+run.stderr;(r/'logs'/('mutation-'+name+'.log')).write_text(out)
 assert run.returncode!=0 and ('oracle mismatch' in out or 'stalled output changed' in out),(name,out[-1000:])
 results.append(dict(name=name,detected=True,returncode=run.returncode))
(r/'artifacts/MUTATION-AUDIT.json').write_text(json.dumps(results,indent=2)+'\n');print('ALL6_NOTIFICATION_MUTANTS_DETECTED')