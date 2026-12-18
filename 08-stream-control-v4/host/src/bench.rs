use crate::{cases, membership, model::*};
use std::{fs::File, hint::black_box, io::Write, time::Instant};
enum Frame {
    Snapshot(Vec<u16>),
    Updates(Vec<(usize, u16)>),
    Packed { rows: Vec<u16>, values: Vec<u16> },
}
struct Fast {
    grid: Vec<u16>,
    banks: [Stats; BANKS],
    maps: [u16; BANKS],
    last: [Stats; REGIONS],
    high: u16,
    trace: u32,
    epoch: u32,
    emitted: u64,
}
impl Fast {
    fn new(maps: [u16; BANKS]) -> Self {
        Self {
            grid: vec![0; BANKS * ROWS],
            banks: [Stats::default(); BANKS],
            maps,
            last: [Stats::default(); REGIONS],
            high: 0,
            trace: 0,
            epoch: 0,
            emitted: 0,
        }
    }
    fn reset(&mut self) {
        self.grid.fill(0);
        self.banks.fill(Stats::default());
        self.last.fill(Stats::default());
        self.high = 0;
        self.trace = 0;
        self.epoch = 0;
        self.emitted = 0;
    }
    #[inline]
    fn update(&mut self, at: usize, v: u16) {
        let old = self.grid[at];
        if v == old {
            return;
        }
        self.grid[at] = v;
        let s = &mut self.banks[at / ROWS];
        s.sum = (s.sum as i64 + v as i64 - old as i64) as u64;
        s.square = (s.square as i64 + (v as i64) * (v as i64) - (old as i64) * (old as i64)) as u64;
        s.nz = (s.nz as i64 + i64::from(v != 0) - i64::from(old != 0)) as u32;
    }
    fn frame(&mut self, f: &Frame) {
        match f {
            Frame::Snapshot(values) => {
                for chunk in 0..BANKS * ROWS / 16 {
                    let at = chunk * 16;
                    if self.grid[at..at + 16] == values[at..at + 16] {
                        continue;
                    }
                    for (i, &v) in values[at..at + 16].iter().enumerate() {
                        self.update(at + i, v);
                    }
                }
            }
            Frame::Packed { rows, values } => {
                for (bank, chunk) in values.chunks(rows.len()).enumerate() {
                    for (&row, &v) in rows.iter().zip(chunk) {
                        self.update(bank * ROWS + row as usize, v);
                    }
                }
            }
            Frame::Updates(u) => {
                for &(at, v) in u {
                    self.update(at, v);
                }
            }
        }
        self.publish();
    }
    fn full_snapshot_frame(&mut self, input: &Frame) {
        if let Frame::Snapshot(values) = input {
            self.grid.copy_from_slice(values);
            for (b, chunk) in values.chunks(ROWS).enumerate() {
                let mut sum = 0u64;
                let mut square = 0u64;
                let mut nz = 0u32;
                for &v in chunk {
                    sum += v as u64;
                    square += (v as u32 * v as u32) as u64;
                    nz += u32::from(v != 0);
                }
                self.banks[b] = Stats {
                    sum,
                    square,
                    nz,
                    cells: 0,
                };
            }
            self.publish();
        } else {
            self.frame(input);
        }
    }
    fn publish(&mut self) {
        let mut now = [Stats::default(); REGIONS];
        for (b, s) in self.banks.iter().enumerate() {
            if self.maps[b] == u16::MAX {
                for out in &mut now {
                    out.sum += s.sum;
                    out.square += s.square;
                    out.nz += s.nz;
                    out.cells += ROWS as u32;
                }
                continue;
            }
            let mut mask = self.maps[b];
            while mask != 0 {
                let r = mask.trailing_zeros() as usize;
                mask &= mask - 1;
                now[r].sum += s.sum;
                now[r].square += s.square;
                now[r].nz += s.nz;
                now[r].cells += ROWS as u32;
            }
        }
        self.epoch += 1;
        for (r, &s) in now.iter().enumerate() {
            let bit = 1 << r;
            let h = s.sum >= (r as u64 + 1) * 200000;
            let was = self.high & bit != 0;
            let old = self.last[r];
            if s.sum != old.sum || s.square != old.square || s.nz != old.nz || h != was {
                self.emitted += 1;
            }
            if h {
                self.high |= bit;
            } else {
                self.high &= !bit;
            }
            let fold = s.sum as u32
                ^ s.square as u32
                ^ (s.square >> 32) as u32
                ^ s.nz
                ^ s.cells
                ^ (r as u32).wrapping_mul(0x9e3779b9)
                ^ self.epoch;
            self.trace = self.trace.rotate_left(5) ^ fold;
        }
        self.last = now;
    }
}
fn prepare(c: Run, fanout: usize, packed: bool) -> (Fast, Vec<Frame>, Oracle) {
    let mut m = Oracle::default();
    for b in 0..BANKS {
        m.maps[b] = membership(b, fanout);
    }
    for r in 0..REGIONS {
        m.rules[r] = 3;
        m.thresholds[r] = (r as u64 + 1) * 200000;
    }
    let fast = Fast::new(m.maps);
    let mut trace = Vec::new();
    for f in 0..c.frames as usize {
        let mut entries = Vec::new();
        for b in 0..BANKS {
            for i in 0..c.limit() {
                let row = address(c, f, i);
                let at = b * ROWS + row;
                let v = value(c, f, i, b, row, m.grid[at]);
                m.grid[at] = v;
                entries.push((at, v));
            }
        }
        if c.flags & 2 != 0 {
            trace.push(Frame::Snapshot(m.grid.clone()));
        } else if packed {
            let rows = entries[..c.limit()]
                .iter()
                .map(|(at, _)| (*at % ROWS) as u16)
                .collect();
            let values = entries.iter().map(|&(_, v)| v).collect();
            trace.push(Frame::Packed { rows, values });
        } else {
            trace.push(Frame::Updates(entries));
        }
        m.publish(false);
    }
    (fast, trace, m)
}
fn validate(fast: &mut Fast, trace: &[Frame], golden: &Oracle, full: bool) {
    let mut oracle = Oracle {
        maps: golden.maps,
        rules: golden.rules,
        thresholds: golden.thresholds,
        ..Oracle::default()
    };
    for frame in trace {
        match frame {
            Frame::Snapshot(v) => oracle.grid.copy_from_slice(v),
            Frame::Packed { rows, values } => {
                for (bank, chunk) in values.chunks(rows.len()).enumerate() {
                    for (&row, &v) in rows.iter().zip(chunk) {
                        oracle.grid[bank * ROWS + row as usize] = v;
                    }
                }
            }
            Frame::Updates(v) => {
                for &(at, value) in v {
                    oracle.grid[at] = value;
                }
            }
        }
        oracle.publish(false);
        if full {
            fast.full_snapshot_frame(frame);
        } else {
            fast.frame(frame);
        }
        assert_eq!(fast.last, oracle.last);
        assert_eq!(fast.grid, oracle.grid);
        assert_eq!(fast.trace, oracle.trace);
        assert_eq!(fast.emitted, oracle.emitted);
        assert_eq!(fast.high, oracle.high);
    }
}
pub fn run(path: &str, packed: bool) {
    let mut out = File::create(path).unwrap();
    for fanout in [1, 4, 16] {
        for c in cases() {
            if packed && c.flags & 2 != 0 {
                continue;
            }
            for method in if c.flags & 2 != 0 {
                vec!["incremental", "full_snapshot"]
            } else {
                vec!["incremental"]
            } {
                let (mut fast, trace, golden) = prepare(c, fanout, packed);
                validate(&mut fast, &trace, &golden, method == "full_snapshot");
                assert_eq!(fast.last, golden.last);
                assert_eq!(fast.trace, golden.trace);
                assert_eq!(fast.emitted, golden.emitted);
                let mut times = Vec::new();
                let mut repetitions = 0u64;
                for _ in 0..8 {
                    let mut total = 0u128;
                    let mut count = 0u64;
                    while total < 50_000_000 {
                        fast.reset();
                        let start = Instant::now();
                        for frame in black_box(&trace) {
                            if method == "full_snapshot" {
                                fast.full_snapshot_frame(frame);
                            } else {
                                fast.frame(frame);
                            }
                        }
                        total += start.elapsed().as_nanos();
                        black_box(&fast);
                        count += 1;
                        assert_eq!(fast.trace, golden.trace);
                        assert_eq!(fast.emitted, golden.emitted);
                    }
                    times.push(total as f64 / count as f64);
                    repetitions += count;
                }
                times.sort_by(f64::total_cmp);
                let median = (times[3] + times[4]) / 2.0;
                let suffix = if packed { "_packed" } else { "" };
                let line=format!("{{\"method\":\"{method}_dense_mask{suffix}\",\"fanout\":{fanout},\"flags\":{},\"frames\":{},\"updates\":{},\"shift\":{},\"pattern\":{},\"seed\":{},\"median_ns\":{median:.3},\"min_ns\":{:.3},\"max_ns\":{:.3},\"trials\":8,\"repetitions\":{repetitions},\"trace\":{},\"emitted\":{}}}",c.flags,c.frames,c.updates,c.shift,c.pattern,c.seed,times[0],times[7],fast.trace,fast.emitted);
                writeln!(out, "{line}").unwrap();
                println!("{line}");
            }
        }
    }
}
pub fn energy_load(seconds: u64, scenario: &str) {
    assert!((1..=60).contains(&seconds));
    let (index, full, packed) = match scenario {
        "dense" => (3, true, false),
        "zero" => (5, false, false),
        "updates" => (1, false, true),
        _ => panic!("dense | zero | updates"),
    };
    let (mut fast, trace, golden) = prepare(cases()[index], 16, packed);
    validate(&mut fast, &trace, &golden, full);
    let start = Instant::now();
    let mut jobs = 0u64;
    while start.elapsed().as_secs_f64() < seconds as f64 {
        fast.reset();
        for frame in black_box(&trace) {
            if full {
                fast.full_snapshot_frame(frame);
            } else {
                fast.frame(frame);
            }
        }
        black_box(&fast);
        jobs += 1;
    }
    assert_eq!(fast.last, golden.last);
    assert_eq!(fast.trace, golden.trace);
    assert_eq!(fast.emitted, golden.emitted);
    println!("{{\"scenario\":\"{scenario}\",\"jobs\":{jobs},\"kernel_wall_seconds\":{:.9},\"reset_included\":true}}",start.elapsed().as_secs_f64());
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn bank_factorized_matches_region_oracle() {
        for fanout in [1, 4, 16] {
            for c in cases() {
                for packed in [false, true] {
                    let (mut f, t, g) = prepare(c, fanout, packed);
                    validate(&mut f, &t, &g, false);
                    assert_eq!(f.last, g.last);
                    assert_eq!(f.trace, g.trace);
                    assert_eq!(f.emitted, g.emitted);
                    f.reset();
                    validate(&mut f, &t, &g, true);
                }
            }
        }
    }
}
