#[cfg(windows)]
mod hardware;
#[cfg(windows)]
mod serial;
use std::{env, fs, path::Path};
const INPUTS: usize = 64;
const HIDDEN: usize = 32;
const OUTPUTS: usize = 10;
#[derive(Clone)]
struct Model {
    w1: Vec<i32>,
    b1: Vec<i32>,
    w2: Vec<i32>,
    b2: Vec<i32>,
    shift: u32,
}
#[derive(Clone, Debug, PartialEq, Eq)]
struct State {
    previous: [i32; INPUTS],
    a: [i32; HIDDEN],
    h: [i32; HIDDEN],
    y: [i32; OUTPUTS],
    known: bool,
}
#[derive(Default, Debug)]
struct Counts {
    mac1: u64,
    mac2: u64,
    cache_hits: u64,
}
impl State {
    fn new(m: &Model) -> Self {
        Self {
            previous: [0; INPUTS],
            a: m.b1.clone().try_into().unwrap(),
            h: [0; HIDDEN],
            y: m.b2.clone().try_into().unwrap(),
            known: false,
        }
    }
    fn run(&mut self, m: &Model, x: &[i32], incremental: bool, c: &mut Counts) {
        assert_eq!(x.len(), INPUTS);
        assert!(x.iter().all(|v| (0..=16).contains(v)));
        if self.known && x == self.previous {
            c.cache_hits += 1;
            return;
        }
        if incremental {
            for (i, (&new, &old)) in x.iter().zip(self.previous.iter()).enumerate() {
                let delta = new - old;
                if delta != 0 {
                    for (j, a) in self.a.iter_mut().enumerate() {
                        *a += delta * m.w1[i * HIDDEN + j];
                        c.mac1 += 1;
                    }
                }
            }
        } else {
            self.a.copy_from_slice(&m.b1);
            self.y.copy_from_slice(&m.b2);
            for (i, &v) in x.iter().enumerate().filter(|(_, v)| **v != 0) {
                for (j, a) in self.a.iter_mut().enumerate() {
                    *a += v * m.w1[i * HIDDEN + j];
                    c.mac1 += 1;
                }
            }
        }
        for j in 0..HIDDEN {
            let new = (self.a[j].max(0) >> m.shift).min(255);
            let operand = if incremental { new - self.h[j] } else { new };
            if operand != 0 {
                for (k, y) in self.y.iter_mut().enumerate() {
                    *y += operand * m.w2[j * OUTPUTS + k];
                    c.mac2 += 1;
                }
            }
            self.h[j] = new;
        }
        self.previous.copy_from_slice(x);
        self.known = true;
    }
    fn class(&self) -> usize {
        let mut best = 0;
        for k in 1..OUTPUTS {
            if self.y[k] > self.y[best] {
                best = k;
            }
        }
        best
    }
}
fn hex(path: &Path, bits: u32, signed: bool) -> Vec<i32> {
    fs::read_to_string(path)
        .unwrap()
        .split_whitespace()
        .map(|s| {
            let v = u32::from_str_radix(s, 16).unwrap();
            if signed && bits < 32 && v & (1 << (bits - 1)) != 0 {
                (v as i64 - (1i64 << bits)) as i32
            } else {
                v as i32
            }
        })
        .collect()
}
fn load(root: &Path) -> Model {
    let config = fs::read_to_string(root.join("config.vh")).unwrap();
    let shift = config
        .lines()
        .find(|s| s.starts_with("`define ML_SHIFT "))
        .unwrap()
        .split_whitespace()
        .last()
        .unwrap()
        .parse()
        .unwrap();
    let m = Model {
        w1: hex(&root.join("w1.hex"), 8, true),
        b1: hex(&root.join("b1.hex"), 32, true),
        w2: hex(&root.join("w2.hex"), 8, true),
        b2: hex(&root.join("b2.hex"), 32, true),
        shift,
    };
    assert_eq!(m.w1.len(), INPUTS * HIDDEN);
    assert_eq!(m.b1.len(), HIDDEN);
    assert_eq!(m.w2.len(), HIDDEN * OUTPUTS);
    assert_eq!(m.b2.len(), OUTPUTS);
    m
}
fn verify(root: &Path) {
    let m = load(root);
    let frames = hex(&root.join("frames.hex"), 8, false);
    let labels = hex(&root.join("labels.hex"), 8, false);
    let ga = hex(&root.join("gold_acc.hex"), 32, true);
    let gh = hex(&root.join("gold_hidden.hex"), 8, false);
    let gy = hex(&root.join("gold_logits.hex"), 32, true);
    let gc = hex(&root.join("gold_class.hex"), 8, false);
    assert_eq!(frames.len(), 2705 * INPUTS);
    assert_eq!(labels.len(), 2705);
    assert_eq!(ga.len(), 2705 * HIDDEN);
    assert_eq!(gh.len(), ga.len());
    assert_eq!(gy.len(), 2705 * OUTPUTS);
    assert_eq!(gc.len(), 2705);
    for (name, start, count) in [
        ("heldout-independent", 0, 1797),
        ("identical-repeat", 1797, 128),
        ("single-pixel-changes", 1925, 256),
        ("progressive-drawing", 2181, 520),
        ("extreme-transitions", 2701, 4),
    ] {
        let mut base = State::new(&m);
        let mut inc = base.clone();
        let mut bc = Counts::default();
        let mut ic = Counts::default();
        let mut correct = 0;
        for f in start..start + count {
            let x = &frames[f * INPUTS..(f + 1) * INPUTS];
            base.run(&m, x, false, &mut bc);
            inc.run(&m, x, true, &mut ic);
            assert_eq!(base, inc, "mode disagreement frame {f}");
            assert_eq!(&base.a, &ga[f * HIDDEN..(f + 1) * HIDDEN], "acc frame {f}");
            assert_eq!(
                &base.h,
                &gh[f * HIDDEN..(f + 1) * HIDDEN],
                "hidden frame {f}"
            );
            assert_eq!(
                &base.y,
                &gy[f * OUTPUTS..(f + 1) * OUTPUTS],
                "logits frame {f}"
            );
            assert_eq!(base.class(), gc[f] as usize, "class frame {f}");
            if labels[f] != 255 && base.class() == labels[f] as usize {
                correct += 1;
            }
        }
        println!("{name}: frames={count}, correct_labeled={correct}, baseline={bc:?}, incremental={ic:?}, exact_all_states=true");
    }
}
fn main() {
    #[cfg(windows)]
    if env::args().nth(1).as_deref() == Some("--hardware") {
        hardware::run(&env::args().nth(2).expect("COM port"));
        return;
    }
    let root = env::args()
        .nth(1)
        .expect("usage: mcpu-ml-check MODEL_DIRECTORY");
    verify(Path::new(&root));
}
#[cfg(test)]
mod tests {
    use super::*;
    fn model() -> Model {
        let mut w1 = vec![0; INPUTS * HIDDEN];
        let mut w2 = vec![0; HIDDEN * OUTPUTS];
        w1[0] = 127;
        w1[HIDDEN] = -126;
        w1[1] = -127;
        w2[0] = 127;
        w2[1] = -127;
        Model {
            w1,
            w2,
            b1: vec![-1; HIDDEN],
            b2: vec![2; OUTPUTS],
            shift: 1,
        }
    }
    #[test]
    fn transitions_clipping_negative_deltas_and_cache() {
        let m = model();
        let mut a = State::new(&m);
        let mut b = a.clone();
        let mut ca = Counts::default();
        let mut cb = Counts::default();
        for (x0, x1) in [
            (0, 0),
            (16, 0),
            (16, 0),
            (16, 16),
            (0, 16),
            (0, 0),
            (1, 1),
            (1, 0),
        ] {
            let mut x = [0; INPUTS];
            x[0] = x0;
            x[1] = x1;
            a.run(&m, &x, false, &mut ca);
            b.run(&m, &x, true, &mut cb);
            assert_eq!(a, b);
        }
        assert_eq!(ca.cache_hits, 1);
        assert_eq!(cb.cache_hits, 1);
    }
    #[test]
    fn first_zero_frame_computes_bias_activations() {
        let mut m = model();
        m.b1[0] = 17;
        let mut a = State::new(&m);
        let mut b = a.clone();
        a.run(&m, &[0; INPUTS], false, &mut Counts::default());
        b.run(&m, &[0; INPUTS], true, &mut Counts::default());
        assert_eq!(a, b);
        assert_eq!(a.h[0], 8);
        assert_eq!(a.y[0], 1018);
    }
    #[test]
    fn tie_break_chooses_first() {
        assert_eq!(State::new(&model()).class(), 0);
    }
    #[test]
    fn deterministic_dense_stress() {
        let m = model();
        let mut a = State::new(&m);
        let mut b = a.clone();
        let mut r = 1729u32;
        for _ in 0..4096 {
            let mut x = [0; INPUTS];
            for v in &mut x {
                r = r.wrapping_mul(1664525).wrapping_add(1013904223);
                *v = (r % 17) as i32;
            }
            a.run(&m, &x, false, &mut Counts::default());
            b.run(&m, &x, true, &mut Counts::default());
            assert_eq!(a, b);
        }
    }
}
