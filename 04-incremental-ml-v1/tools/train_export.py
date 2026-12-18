"""Offline training/export worker. No FPGA or serial access.
Inputs: official UCI optdigits.zip. Outputs: integer model, ROMs, metrics.
Training and activation scale calibration use only the official training split.
"""
from pathlib import Path
import hashlib
import json
import platform
import zipfile
import numpy as np
import sklearn
from sklearn.neural_network import MLPClassifier

ROOT = Path(__file__).resolve().parents[1]

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def hexfile(name, values, bits):
    path = ROOT / 'model' / name
    mask = (1 << bits) - 1
    path.write_text(''.join(f'{int(v) & mask:0{(bits+3)//4}x}\n' for v in np.asarray(values).flat))

def main():
    with zipfile.ZipFile(ROOT / 'data/optdigits.zip') as archive:
        arrays = []
        for name, count in [('optdigits.tra',3823), ('optdigits.tes',1797)]:
            entry = next(n for n in archive.namelist() if n.rsplit('/',1)[-1] == name)
            payload = archive.read(entry)
            (ROOT / 'data' / name).write_bytes(payload)
            array = np.loadtxt(payload.splitlines(),delimiter=',',dtype=np.int64)
            assert array.shape == (count,65)
            assert ((array[:,:64]>=0)&(array[:,:64]<=16)).all()
            assert ((array[:,64]>=0)&(array[:,64]<=9)).all()
            arrays.append(array)
    train, test = arrays
    net = MLPClassifier(hidden_layer_sizes=(32,),activation='relu',random_state=1729,
        max_iter=600,early_stopping=True,validation_fraction=0.15,n_iter_no_change=30,
        learning_rate_init=0.003,alpha=0.001)
    net.fit(train[:,:64]/16,train[:,64])
    w1f,w2f = net.coefs_
    b1f,b2f = net.intercepts_
    k1 = 2.0**np.floor(np.log2(127/np.abs(w1f).max()))
    k2 = 2.0**np.floor(np.log2(127/np.abs(w2f).max()))
    w1 = np.rint(w1f*k1).astype(np.int64)
    b1 = np.rint(b1f*16*k1).astype(np.int64)
    w2 = np.rint(w2f*k2).astype(np.int64)
    train_acc = train[:,:64]@w1+b1
    shift = max(0,int(np.ceil(np.log2(max(1,int(train_acc.max()))/255))))
    b2 = np.rint(b2f*(k2*16*k1/(1<<shift))).astype(np.int64)
    def infer(x):
        a = x@w1+b1
        h = np.clip(np.maximum(a,0)//(1<<shift),0,255)
        y = h@w2+b2
        return a,h,y
    bounds1 = np.abs(b1)+16*np.abs(w1).sum(axis=0)
    bounds2 = np.abs(b2)+255*np.abs(w2).sum(axis=0)
    assert max(bounds1.max(),bounds2.max()) < (1<<31)
    assert max(np.abs(w1).max(),np.abs(w2).max()) <= 127
    a,h,y = infer(test[:,:64])
    model = dict(schema='mcpu-integer-mlp-v1',inputs=64,hidden=32,outputs=10,
        activation_shift=shift,w1=w1.tolist(),b1=b1.tolist(),w2=w2.tolist(),b2=b2.tolist(),
        tie_break='lowest-class-index',activation='clamp(floor(max(acc,0)/2**shift),0,255)',
        weights_order='input-major then output',scales=dict(k1=k1,k2=k2))
    (ROOT/'model/model.json').write_text(json.dumps(model,indent=2)+'\n')
    for name,values,bits in [('w1.hex',w1,8),('b1.hex',b1,32),('w2.hex',w2,8),('b2.hex',b2,32)]:
        hexfile(name,values,bits)
    # Each scenario starts from reset. Only unmodified official images get labels.
    frames=[]; labels=[]; scenarios=[]
    def add(name, xs, ys):
        scenarios.append(dict(name=name,start=len(frames),count=len(xs)))
        frames.extend(np.asarray(xs,dtype=np.int64)); labels.extend(map(int,ys))
    add('heldout-independent',test[:,:64],test[:,64])
    add('identical-repeat',np.tile(test[0,:64],(128,1)),[int(test[0,64])]*128)
    rng=np.random.default_rng(1729)
    x=test[1,:64].copy(); xs=[x.copy()]
    for i in range(255):
        p=int(rng.integers(64)); x[p]=(int(x[p])+1+int(rng.integers(16)))%17
        xs.append(x.copy())
    add('single-pixel-changes',xs,[255]*len(xs))
    xs=[]
    for digit in test[:8,:64]:
        x=np.zeros(64,dtype=np.int64); xs.append(x.copy())
        for p in range(64):
            x[p]=digit[p]; xs.append(x.copy())
    add('progressive-drawing',xs,[255]*len(xs))
    xs=np.array([np.zeros(64),np.full(64,16),np.zeros(64),np.full(64,16)],dtype=np.int64)
    add('extreme-transitions',xs,[255]*len(xs))
    frames=np.array(frames); labels=np.array(labels)
    aa,hh,yy=infer(frames)
    hexfile('frames.hex',frames,8); hexfile('labels.hex',labels,8)
    hexfile('gold_acc.hex',aa,32); hexfile('gold_hidden.hex',hh,8); hexfile('gold_logits.hex',yy,32)
    hexfile('gold_class.hex',np.argmax(yy,axis=1),8)
    (ROOT/'model/scenarios.json').write_text(json.dumps(scenarios,indent=2)+'\n')
    (ROOT/'model/config.vh').write_text(f'`define ML_HIDDEN 32\n`define ML_SHIFT {shift}\n`define ML_FRAMES {len(frames)}\n')
    metrics=dict(seed=1729,training_rows=len(train),test_rows=len(test),training_iterations=int(net.n_iter_),
        float_test_correct=int((net.predict(test[:,:64]/16)==test[:,64]).sum()),
        integer_test_correct=int((y.argmax(axis=1)==test[:,64]).sum()),
        activation_shift=shift,acc1_abs_bound=int(bounds1.max()),acc2_abs_bound=int(bounds2.max()),
        frames=len(frames),python=platform.python_version(),numpy=np.__version__,sklearn=sklearn.__version__,
        data_sha256={n:sha(ROOT/'data'/n) for n in ['optdigits.zip','optdigits.tra','optdigits.tes']})
    (ROOT/'model/training-metrics.json').write_text(json.dumps(metrics,indent=2)+'\n')
    print(json.dumps(metrics,indent=2))

if __name__=='__main__':
    main()