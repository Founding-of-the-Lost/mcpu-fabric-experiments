from pathlib import Path
import subprocess,shutil,re,json,hashlib
s=Path(__file__).resolve().parent;b=Path(r'C:\AMDDesignTools\2025.2\Vivado\bin');expected=hashlib.sha256((s/'rtl/fabric_engine.v').read_bytes()).hexdigest()
groups=[('XSIM-SELECTED.json',['counter_transition','contexts','context_adversarial','context_routing','legacy']),('XSIM-REMAINING.json',['nodes','benchmark','safety','context_bench','context_stress','context_fill','context_notify','memory_self_test'])]
for receipt,names in groups:
 results=[]
 for name in names:
  w=s/'xsim'/name;w.mkdir(parents=True,exist_ok=True)
  for f in (s/'tests').glob('*.txt'):shutil.copy2(f,w/f.name)
  codes={}
  for tool,args in [('xvlog',['--sv',str(s/'rtl/fabric_engine.v'),str(s/'tests'/('tb_'+name+'.sv'))]),('xelab',['--timescale','1ns/1ps','tb_'+name,'-s','test_'+name]),('xsim',['test_'+name,'-runall'])]:
   p=subprocess.Popen([str(b/(tool+'.bat')),*args],cwd=w,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
   try:text,_=p.communicate(timeout=1800 if tool=='xsim' else 300)
   except subprocess.TimeoutExpired:
    subprocess.run(['taskkill.exe','/PID',str(p.pid),'/T','/F'],capture_output=True);text,_=p.communicate();(s/'logs'/f'xsim-{name}-{tool}.log').write_text(text+'\nERROR: controller timeout');raise
   (s/'logs'/f'xsim-{name}-{tool}.log').write_text(text);codes[tool]=p.returncode
   assert p.returncode==0 and not re.search(r'^\s*(Fatal|FATAL|ERROR|Error):',text,re.M),(name,tool,text[-2000:])
   if tool=='xsim':assert re.search(r'^ALL_[A-Z0-9_]*PASS\b',text,re.M),(name,text[-2000:])
   assert hashlib.sha256((s/'rtl/fabric_engine.v').read_bytes()).hexdigest()==expected
  results.append(dict(name=name,native_returncodes=codes));print('C11_XSIM_PASS',name,flush=True)
 (s/receipt).write_text(json.dumps(dict(scope='RTL simulation only; no physical acceptance',rtl_sha256=expected,passed=names,results=results),indent=2))
