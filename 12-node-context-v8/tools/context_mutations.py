# Deliberate unsafe context variants. Never used for programming.
from pathlib import Path
import os
import subprocess,json
r=Path(os.environ.get('MCPU_BUILD_ROOT','/opt/mcpu-context-v8'));src=(r/'rtl/fabric_engine.v').read_text();d=r/'tests/context-mutants';d.mkdir(exist_ok=True);tools=Path('/root/.apio/packages/oss-cad-suite/bin');variants={}
def add(name,old,new,suite='contexts'):
 assert src.count(old)==1,(name,src.count(old));variants[name]=(src.replace(old,new),suite)
add('missing_inflight_reservation',"({1'b0,count}+p_flight<6'd16)","count<16")
add('cross_context_node_source','ctx_out[{p_c0,NODE}]',"ctx_out[{2'd0,NODE}]")
add('wrong_accumulator_prior','p_prior1[i]<=source_pool[32+i];','p_prior1[i]<=ctx_out[i];')
add('shared_context_epoch','source_pool[49]=context_sources?ctx_next_epoch[p_c0]','source_pool[49]=context_sources?ctx_next_epoch[0]')
add('issue_context_tag',"fifo[wr]<={1'b0,p_c3,p_values","fifo[wr]<={1'b0,p_next,p_values")
add('full_evaluation_false_publications','(nf[n][3]&&p_semantic3[n])','(nf[n][3]&&p_execute3[n])','context_notify')
variants['shared_dependency_history']=(src.replace('ctx_valid[p_c1][i]','ctx_valid[0][i]').replace('ctx_last_a[{p_c1,i[3:0]}]','ctx_last_a[i]').replace('ctx_last_b[{p_c1,i[3:0]}]','ctx_last_b[i]'),'contexts')
add('missing_source_route_activation',"route_low_a[i]<=8'b1<<shadow_sa[i][2:0];","route_low_a[i]<=route_low_a[i];",'context_routing')
results=[]
for name,(source,suite)in variants.items():
 p=d/(name+'.v');p.write_text(source)
 subprocess.run([str(tools/'iverilog'),'-g2012','-s','tb_'+suite,'-o',str(d/name),str(p),str(r/('tests/tb_'+suite+'.sv'))],check=True,capture_output=True)
 run=subprocess.run([str(tools/'vvp'),str(d/name)],cwd=r/'tests',capture_output=True,text=True,timeout=120);output=run.stdout+run.stderr;(r/'logs'/('mutation-context-'+name+'.log')).write_text(output)
 assert run.returncode!=0 and any(x in output for x in ['mismatch fields=','FIFO credit overflow','same-context operand/commit hazard']),(name,output[-1200:])
 results.append(dict(name=name,detected=True,returncode=run.returncode))
(r/'artifacts/context-mutation-audit.json').write_text(json.dumps(results,indent=2)+'\n');print('ALL8_CONTEXT_MUTANTS_DETECTED')
