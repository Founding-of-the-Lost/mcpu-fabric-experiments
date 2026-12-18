"""Compare assembled frame data with independently decoded .bit data. No hardware writes."""
from pathlib import Path
import argparse,hashlib,json,re
ECC_WORD=50;ECC_MASK=0x1fff

def compare(expected,actual):
 bad=[]
 for frame in expected.keys()|actual.keys():
  e=expected.get(frame,[0]*101);a=actual.get(frame,[0]*101)
  for word,(x,y) in enumerate(zip(e,a)):
   mask=(~ECC_MASK)&0xffffffff if word==ECC_WORD else 0xffffffff
   if (x^y)&mask:bad.append((frame,word,(x^y)&mask))
 return bad

def verify(root):
 expected={};actual={};decoded=0
 for line in (root/'bank.frames').read_text().splitlines():
  address,payload=line.split();frame=int(address,16);assert frame not in expected
  words=[int(x,16) for x in payload.split(',')];assert len(words)==101 and all(0<=x<=0xffffffff for x in words);expected[frame]=words
 with (root/'bank.bits').open() as f:
  for line in f:
   m=re.fullmatch(r'bit_([0-9a-fA-F]{8})_(\d{3})_(\d{2})\s*',line);assert m,repr(line[:80])
   frame=int(m[1],16);word=int(m[2]);bit=int(m[3]);assert 0<=word<101 and 0<=bit<32
   words=actual.setdefault(frame,[0]*101);assert not words[word]&(1<<bit),'duplicate decoded bit';words[word]|=1<<bit;decoded+=1
 bad=compare(expected,actual);assert not bad,('configuration data mismatch',bad[:20],len(bad))
 frame=next(iter(expected));actual.setdefault(frame,[0]*101)[0]^=1
 assert compare(expected,actual)==[(frame,0,1)],'deliberate checker fault escaped'
 actual[frame][0]^=1
 sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
 result=dict(scope='Configuration frame-word round trip only; excludes frame ECC bits word50[12:0], not FPGA logical equivalence or physical readback',verified=True,frames=len(expected),words_compared=len(expected)*101,decoded_one_bits=decoded,deliberate_bit_change_detected=True,files={n:sha(root/n) for n in ['bank.frames','bank.bits','artifacts/mcpu_banked.bit']})
 (root/'artifacts/FRAME-ROUNDTRIP.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps({k:v for k,v in result.items() if k!='files'},indent=2))
if __name__=='__main__':
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--root',required=True,type=Path);verify(p.parse_args().root)
