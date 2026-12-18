"""Summarize saved physical packets; does not contact/program hardware."""
from pathlib import Path
import binascii
import hashlib
import json
import re
ROOT=Path(__file__).resolve().parents[1]

def main():
    raw=(ROOT/'logs/physical-tests.log').read_bytes()
    log=raw.decode('utf-16' if raw[:2] in (b'\xff\xfe',b'\xfe\xff') else 'utf-8-sig')
    assert 'ALL_PHYSICAL_RUNS_PASS runs=30' in log
    runs=[]
    for line in log.splitlines():
        if not line.startswith('PASS '):
            continue
        b=bytes.fromhex(line.split('raw=')[1])
        assert len(b)==64 and b[:4]==b'MCL1' and b[5]==0
        assert binascii.crc_hqx(b[:62],0xffff)==int.from_bytes(b[62:],'little')
        assert int.from_bytes(b[28:32],'little')==0
        repeat,scenario,mode=map(int,re.match(r'PASS repeat=(\d+) scenario=(\d+) mode=(\d+)',line).groups())
        assert b[4]==scenario*2+mode
        runs.append(dict(repeat=repeat,scenario=scenario,mode=mode,
            frames=int.from_bytes(b[6:8],'little'),cycles=int.from_bytes(b[8:16],'little'),
            mac1=int.from_bytes(b[16:20],'little'),mac2=int.from_bytes(b[20:24],'little'),
            cache_hits=int.from_bytes(b[24:28],'little'),correct_labeled=int.from_bytes(b[32:36],'little'),
            fingerprint=f'{int.from_bytes(b[36:40],"little"):08x}'))
    assert len(runs)==30
    scenarios=json.loads((ROOT/'model/scenarios.json').read_text())
    summary=[]
    for s,descriptor in enumerate(scenarios):
        pair=[]
        for mode in range(2):
            selected=[r for r in runs if r['scenario']==s and r['mode']==mode]
            assert len(selected)==3
            for r in selected:
                assert r['frames']==descriptor['count']
                assert all(r[k]==selected[0][k] for k in ['frames','cycles','mac1','mac2','cache_hits','correct_labeled','fingerprint'])
            pair.append(selected[0])
        assert pair[0]['fingerprint']==pair[1]['fingerprint']
        summary.append(dict(name=descriptor['name'],frames=descriptor['count'],
            ordinary_cycles=pair[0]['cycles'],incremental_cycles=pair[1]['cycles'],
            ordinary_ms_at_50MHz=pair[0]['cycles']/50000,incremental_ms_at_50MHz=pair[1]['cycles']/50000,
            cycle_speedup=pair[0]['cycles']/pair[1]['cycles'],
            ordinary_mac1=pair[0]['mac1'],incremental_mac1=pair[1]['mac1'],
            ordinary_mac2=pair[0]['mac2'],incremental_mac2=pair[1]['mac2']))
    metrics=dict(physical_runs=len(runs),total_frames=sum(r['frames'] for r in runs),
        clock_hz=50000000,internal_mismatches=0,unique_heldout_correct=1722,unique_heldout_examples=1797,
        integer_accuracy=1722/1797,bitstream_sha256=hashlib.sha256((ROOT/'artifacts/mcpu_ml.bit').read_bytes()).hexdigest(),
        timing=json.loads((ROOT/'artifacts/routing.json').read_text())['fmax'],
        scenarios=summary,scope='Internal inference cycles; synthetic temporal sequences; not CPU/GPU or energy comparison',runs=runs)
    (ROOT/'artifacts/physical-summary.json').write_text(json.dumps(metrics,indent=2)+'\n')
    print(json.dumps({k:v for k,v in metrics.items() if k!='runs'},indent=2))

if __name__=='__main__':
    main()