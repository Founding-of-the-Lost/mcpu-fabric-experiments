use crate::{
    cases, membership,
    model::{source_address, source_value, Model, Rule, SourceConfig, Stats, N, R},
};
use std::{fs::File, hint::black_box, io::Write, time::Instant};
enum Frame {
    Snapshot(Vec<u16>),
    Updates(Vec<(u16, u16)>),
}
struct Trace {
    frames: Vec<Frame>,
    golden: Vec<[Stats; R]>,
    trace: u32,
    emitted: u64,
}
struct Fast {
    grid: Vec<u16>,
    maps: [u16; 256],
    rules: [Rule; R],
    stats: [Stats; R],
    last: [Stats; R],
    high: u16,
    trace: u32,
    epoch: u32,
    dirty: u16,
    emitted: u64,
}
impl Fast {
    fn new(m: &Model) -> Self {
        Self {
            grid: vec![0; N],
            maps: m.maps,
            rules: m.rules,
            stats: m.stats,
            last: m.stats,
            high: 0,
            trace: 0,
            epoch: 0,
            dirty: 0,
            emitted: 0,
        }
    }
    fn reset(&mut self) {
        self.grid.fill(0);
        for r in 0..R {
            self.stats[r] = Stats {
                cells: self.stats[r].cells,
                ..Stats::default()
            };
            self.last[r] = self.stats[r];
        }
        self.high = 0;
        self.trace = 0;
        self.epoch = 0;
        self.dirty = 0;
        self.emitted = 0;
    }
    #[inline]
    fn update(&mut self, a: usize, v: u16) {
        let old = self.grid[a];
        if v == old {
            return;
        }
        self.grid[a] = v;
        let mask = self.maps[crate::model::tile(a)];
        self.dirty |= mask;
        let delta = v as i64 - old as i64;
        let square = (v as i64) * (v as i64) - (old as i64) * (old as i64);
        let nz = i64::from(v != 0) - i64::from(old != 0);
        let mut remaining = mask;
        while remaining != 0 {
            let r = remaining.trailing_zeros() as usize;
            remaining &= remaining - 1;
            let s = &mut self.stats[r];
            s.sum = (s.sum as i64 + delta) as u64;
            s.square = (s.square as i64 + square) as u64;
            s.nz = (s.nz as i64 + nz) as u32;
        }
    }
    fn frame(&mut self, input: &Frame) {
        match input {
            Frame::Updates(updates) => {
                for &(a, v) in updates {
                    self.update(a as usize, v);
                }
            }
            Frame::Snapshot(values) => {
                // Native slice equality supplies an unchanged-chunk fast path, not a naive per-cell scan.
                for chunk in 0..N / 16 {
                    let a = chunk * 16;
                    if self.grid[a..a + 16] == values[a..a + 16] {
                        continue;
                    }
                    for (offset, &v) in values[a..a + 16].iter().enumerate() {
                        self.update(a + offset, v);
                    }
                }
            }
        }
        self.epoch += 1;
        for r in 0..R {
            let s = self.stats[r];
            if self.dirty & (1 << r) != 0 {
                let high = s.sum >= self.rules[r].threshold;
                let was = self.high & (1 << r) != 0;
                let changed = s.sum != self.last[r].sum
                    || s.square != self.last[r].square
                    || s.nz != self.last[r].nz;
                if (self.rules[r].mode & 1 != 0 && changed)
                    || (self.rules[r].mode & 2 != 0 && high != was)
                {
                    self.emitted += 1;
                }
                if high {
                    self.high |= 1 << r;
                } else {
                    self.high &= !(1 << r);
                }
                self.last[r] = s;
            }
            let fold = s.sum as u32
                ^ (s.sum >> 32) as u32
                ^ s.square as u32
                ^ (s.square >> 32) as u32
                ^ s.nz
                ^ s.cells
                ^ (r as u32).wrapping_mul(0x9e3779b9)
                ^ self.epoch;
            self.trace = self.trace.rotate_left(5) ^ fold;
        }
        self.dirty = 0;
    }
    fn run(&mut self, trace: &Trace) {
        for f in &trace.frames {
            self.frame(f);
        }
    }
}
fn prepare(
    fanout: u8,
    flags: u8,
    frames: u16,
    updates: u16,
    shift: u8,
    pattern: u8,
) -> (Fast, Trace) {
    let mut m = Model::default();
    for t in 0..256 {
        m.maps[t] = membership(t, fanout);
    }
    for r in 0..R {
        m.rules[r] = Rule {
            mode: 3,
            threshold: (r as u64 + 1) * 200000,
        };
    }
    m.stats = m.full_reference();
    m.last = m.stats;
    m.high = 0; // Every configured threshold is positive; the zero initial grid is low.
    let fast = Fast::new(&m);
    let n = if flags & 2 != 0 || updates == 0 {
        N
    } else {
        updates as usize
    };
    let mut trace = Trace {
        frames: Vec::new(),
        golden: Vec::new(),
        trace: 0,
        emitted: 0,
    };
    for frame in 0..frames {
        let mut entries = Vec::with_capacity(n);
        for i in 0..n {
            let a = source_address(frame, i, n, flags, pattern, 0x1234);
            let v = source_value(
                a,
                m.grid[a as usize],
                frame,
                i,
                SourceConfig {
                    mode: flags,
                    pattern,
                    shift,
                    seed: 0x1234,
                },
            );
            m.grid[a as usize] = v;
            entries.push((a, v));
        }
        if flags & 2 != 0 {
            trace.frames.push(Frame::Snapshot(m.grid.clone()));
        } else {
            trace.frames.push(Frame::Updates(entries));
        }
        m.stats = m.full_reference();
        m.publish(false);
        assert_eq!(m.errors, 0);
        trace.golden.push(m.stats);
    }
    trace.trace = m.trace;
    trace.emitted = m.emitted;
    (fast, trace)
}
pub fn run(path: &str) {
    let mut out = File::create(path).unwrap();
    let mut empty = Vec::new();
    for _ in 0..10000 {
        let t = Instant::now();
        black_box(());
        empty.push(t.elapsed().as_nanos());
    }
    empty.sort_unstable();
    writeln!(
        out,
        "{{\"type\":\"timer\",\"median_empty_ns\":{},\"subtracted\":false}}",
        empty[empty.len() / 2]
    )
    .unwrap();
    for fanout in [1, 4, 16] {
        for (flags, frames, updates, shift, pattern) in cases() {
            let (mut fast, trace) = prepare(fanout, flags, frames, updates, shift, pattern);
            for (i, frame) in trace.frames.iter().enumerate() {
                fast.frame(frame);
                assert_eq!(
                    fast.stats, trace.golden[i],
                    "CPU/oracle disagreement frame {i}"
                );
            }
            assert_eq!(fast.trace, trace.trace);
            assert_eq!(fast.emitted, trace.emitted);
            let mut times = Vec::new();
            let mut repetitions = 0u64;
            for _trial in 0..8 {
                let mut total = 0u128;
                let mut count = 0u64;
                while total < 50_000_000 {
                    fast.reset(); // excluded, as FPGA RUN also clears state outside its compute interval
                    let t = Instant::now();
                    fast.run(black_box(&trace));
                    let elapsed = t.elapsed().as_nanos();
                    black_box(&fast);
                    total += elapsed;
                    count += 1;
                    assert_eq!(fast.trace, trace.trace);
                    assert_eq!(fast.emitted, trace.emitted);
                }
                repetitions += count;
                times.push(total as f64 / count as f64);
            }
            times.sort_by(f64::total_cmp);
            let median = (times[3] + times[4]) / 2.0;
            let line=format!("{{\"type\":\"cpu\",\"fanout\":{fanout},\"flags\":{flags},\"frames\":{frames},\"updates\":{updates},\"shift\":{shift},\"pattern\":{pattern},\"median_ns\":{median:.3},\"min_ns\":{:.3},\"max_ns\":{:.3},\"trials\":8,\"repetitions\":{repetitions},\"trace\":{},\"emitted\":{}}}",times[0],times[7],trace.trace,trace.emitted);
            writeln!(out, "{line}").unwrap();
            println!("{line}");
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn optimized_snapshot_and_events_match_full_reference() {
        for fanout in [1, 4, 16] {
            for (flags, frames, updates, shift, pattern) in
                [(0, 2, 8, 0, 1), (2, 2, 0, 16, 1), (0, 3, 4, 0, 4)]
            {
                let (mut fast, trace) = prepare(fanout, flags, frames, updates, shift, pattern);
                fast.run(&trace);
                assert_eq!(fast.stats, *trace.golden.last().unwrap());
                assert_eq!(fast.trace, trace.trace);
                assert_eq!(fast.emitted, trace.emitted);
            }
        }
    }
}
