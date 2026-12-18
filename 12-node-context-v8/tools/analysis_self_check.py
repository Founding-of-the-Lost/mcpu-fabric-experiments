from pathlib import Path
import tempfile,shutil,json
s=Path(r'C:\Users\user\AppData\Local\Temp\mcpu-context-v8')
with tempfile.TemporaryDirectory(prefix='mcpu-analysis-self-check-') as folder:
 r=Path(folder)
 for d in ('logs','artifacts','tools','tests'):(r/d).mkdir()
 for source,dest in [('context-benchmark.mcpu.txt','context-benchmark-raw.jsonl'),('context-dense64.mcpu.txt','context-dense64-raw.jsonl')]:
  with (r/'logs'/dest).open('w') as f:
   for line in (s/'tests'/source).read_text().splitlines():
    a,b=line.split();f.write(json.dumps(dict(request=a,response=b))+'\n')
 shutil.copy2(s/'logs/v7-dense64-baseline-raw.jsonl',r/'logs/v7-dense64-baseline-raw.jsonl')
 shutil.copy2(s/'tests/context-benchmark-index.json',r/'tests/context-benchmark-index.json')
 code=(s/'tools/analyze_context_results.py').read_text().replace('Physical RAM-resident component kernels; setup/UART excluded; not system speedup or energy','ANALYSIS SELF-CHECK with software-generated v8 fixtures; not physical v8 results').replace('ALL_CONTEXT_PHYSICAL_ANALYSIS_PASS','ANALYSIS_FIXTURE_SELF_CHECK_PASS')
 exec(compile(code,'analysis-self-check','exec'),{'__file__':str(r/'tools/analyze.py')})