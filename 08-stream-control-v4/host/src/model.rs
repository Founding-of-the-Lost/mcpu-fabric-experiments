pub const BANKS: usize = 32;
pub const ROWS: usize = 2048;
pub const REGIONS: usize = 16;
#[derive(Clone, Copy, Default, Debug, PartialEq, Eq)]
pub struct Stats {
    pub sum: u64,
    pub square: u64,
    pub nz: u32,
    pub cells: u32,
}
#[derive(Clone, Copy, Debug)]
pub struct Run {
    pub flags: u8,
    pub frames: u16,
    pub updates: u16,
    pub shift: u8,
    pub pattern: u8,
    pub seed: u32,
}
impl Run {
    pub fn limit(self) -> usize {
        if self.updates == 0 {
            ROWS
        } else {
            self.updates as usize
        }
    }
}
pub fn address(c: Run, frame: usize, index: usize) -> usize {
    if c.flags & 2 != 0 {
        index
    } else if c.pattern == 4 {
        c.seed as usize % ROWS
    } else {
        ((frame * c.limit() + index) * 40503 + c.seed as usize) % ROWS
    }
}
pub fn value(c: Run, frame: usize, index: usize, bank: usize, row: usize, old: u16) -> u16 {
    let base = ((bank * ROWS + row) as u16).wrapping_mul(17) ^ c.seed as u16;
    match c.pattern {
        0 => base,
        1 => {
            if c.flags & 2 == 0
                || (row & ((1usize << c.shift) - 1)) == (frame & ((1usize << c.shift) - 1))
            {
                base.wrapping_add((frame as u16 + 1).wrapping_mul(31))
            } else {
                old
            }
        }
        2 => {
            if frame % 2 == 0 {
                u16::MAX
            } else {
                0
            }
        }
        3 => 0,
        4 => {
            if index % 2 == 0 {
                0
            } else {
                u16::MAX
            }
        }
        _ => panic!("invalid source"),
    }
}
pub fn crc(bytes: &[u8]) -> u16 {
    let mut c = 0xffffu16;
    for &b in bytes {
        c ^= (b as u16) << 8;
        for _ in 0..8 {
            c = if c & 0x8000 != 0 {
                (c << 1) ^ 0x1021
            } else {
                c << 1
            };
        }
    }
    c
}
pub fn command(op: u8, flags: u8, args: [u8; 16], seq: u8) -> [u8; 24] {
    let mut p = [0; 24];
    p[..6].copy_from_slice(&[0xa5, 0x5a, 7, op, seq, flags]);
    p[6..22].copy_from_slice(&args);
    let c = crc(&p[2..22]);
    p[22..].copy_from_slice(&c.to_le_bytes());
    p
}
pub fn run_args(c: Run) -> [u8; 16] {
    let mut a = [0; 16];
    a[..2].copy_from_slice(&c.frames.to_le_bytes());
    a[2..4].copy_from_slice(&c.updates.to_le_bytes());
    a[4] = c.shift;
    a[5] = c.pattern;
    a[6..10].copy_from_slice(&c.seed.to_le_bytes());
    a
}
pub fn put(bytes: &mut [u8], offset: usize, value: u64, width: usize) {
    bytes[offset..offset + width].copy_from_slice(&value.to_le_bytes()[..width]);
}
pub fn get(bytes: &[u8], offset: usize, width: usize) -> u64 {
    let mut x = [0; 8];
    x[..width].copy_from_slice(&bytes[offset..offset + width]);
    u64::from_le_bytes(x)
}
#[derive(Clone)]
pub struct Oracle {
    pub grid: Vec<u16>,
    pub maps: [u16; BANKS],
    pub thresholds: [u64; REGIONS],
    pub rules: [u8; REGIONS],
    pub last: [Stats; REGIONS],
    pub high: u16,
    pub events: u16,
    pub rising: u16,
    pub falling: u16,
    pub epoch: u32,
    pub generation: u32,
    pub trace: u32,
    pub cycles: u64,
    pub verification: u64,
    pub accepted: u64,
    pub changed: u64,
    pub emitted: u64,
    pub errors: u16,
    pub first_bad: u8,
    pub reductions: u64,
    pub compute_reads: u32,
    pub bank_mask: u32,
    pub source: Run,
    pub read_address: u16,
    pub read_value: u16,
}
impl Default for Oracle {
    fn default() -> Self {
        Self {
            grid: vec![0; BANKS * ROWS],
            maps: [0; BANKS],
            thresholds: [1; REGIONS],
            rules: [0; REGIONS],
            last: [Stats::default(); REGIONS],
            high: 0,
            events: 0,
            rising: 0,
            falling: 0,
            epoch: 0,
            generation: 0,
            trace: 0,
            cycles: 0,
            verification: 0,
            accepted: 0,
            changed: 0,
            emitted: 0,
            errors: 0,
            first_bad: 255,
            reductions: 0,
            compute_reads: 0,
            bank_mask: u32::MAX,
            source: Run {
                flags: 0,
                frames: 0,
                updates: 0,
                shift: 0,
                pattern: 0,
                seed: 0,
            },
            read_address: 0,
            read_value: 0,
        }
    }
}
impl Oracle {
    // Region-first, raw-memory recomputation, separate from the timed bank-factorized CPU.
    pub fn full(&self) -> [Stats; REGIONS] {
        let mut result = [Stats::default(); REGIONS];
        for (r, s) in result.iter_mut().enumerate() {
            for (b, chunk) in self.grid.chunks(ROWS).enumerate() {
                if self.maps[b] & (1 << r) != 0 {
                    for &v in chunk {
                        s.sum += v as u64;
                        s.square += (v as u64) * (v as u64);
                        s.nz += u32::from(v != 0);
                        s.cells += 1;
                    }
                }
            }
        }
        result
    }
    pub fn publish(&mut self, config: bool) {
        let now = self.full();
        self.epoch += 1;
        self.events = 0;
        self.rising = 0;
        self.falling = 0;
        for (r, &s) in now.iter().enumerate() {
            let bit = 1 << r;
            let h = s.sum >= self.thresholds[r];
            let was = self.high & bit != 0;
            if config
                || (self.rules[r] & 1 != 0
                    && (s.sum != self.last[r].sum
                        || s.square != self.last[r].square
                        || s.nz != self.last[r].nz))
                || (self.rules[r] & 2 != 0 && h != was)
            {
                self.events |= bit;
                self.emitted += 1;
            }
            if h && !was {
                self.rising |= bit;
            }
            if !h && was {
                self.falling |= bit;
            }
            if h {
                self.high |= bit;
            } else {
                self.high &= !bit;
            }
            let fold = s.sum as u32
                ^ (s.square as u32)
                ^ ((s.square >> 32) as u32)
                ^ s.nz
                ^ s.cells
                ^ (r as u32).wrapping_mul(0x9e3779b9)
                ^ self.epoch;
            self.trace = self.trace.rotate_left(5) ^ fold;
        }
        self.last = now;
    }
    pub fn execute(&mut self, op: u8, flags: u8, a: [u8; 16]) -> u8 {
        match op {
            0 => {
                if flags != 0 || a != [0; 16] {
                    return 2;
                }
            }
            1 => {
                if flags != 0 || a != [0; 16] {
                    return 2;
                }
                *self = Self::default();
            }
            2 => {
                if flags != 0 || a[0] >= 32 || a[3..].iter().any(|&v| v != 0) {
                    return 2;
                }
                self.maps[a[0] as usize] = u16::from_le_bytes([a[1], a[2]]);
                self.generation += 1;
                self.reductions = if op == 2 { 32 } else { 0 };
                self.compute_reads = 0;
                self.publish(true);
            }
            3 => {
                if flags != 0 || a[0] >= 16 || a[1] > 3 || a[10..].iter().any(|&v| v != 0) {
                    return 2;
                }
                self.thresholds[a[0] as usize] = get(&a, 2, 8);
                self.rules[a[0] as usize] = a[1];
                self.generation += 1;
                self.reductions = if op == 2 { 32 } else { 0 };
                self.compute_reads = 0;
                self.publish(true);
            }
            6 => {
                if flags != 0 || a[4..].iter().any(|&v| v != 0) {
                    return 2;
                }
                let addr = get(&a, 0, 2) as usize;
                let val = get(&a, 2, 2) as u16;
                self.accepted = 1;
                self.changed = u64::from(self.grid[addr] != val);
                self.reductions = u64::from(self.grid[addr] != val && self.maps[addr / ROWS] != 0);
                self.compute_reads = 0;
                self.grid[addr] = val;
                self.read_address = addr as u16;
                self.read_value = val;
                self.cycles = 0;
                self.verification = 0;
                self.publish(false);
            }
            8 => {
                let c = Run {
                    flags,
                    frames: get(&a, 0, 2) as u16,
                    updates: get(&a, 2, 2) as u16,
                    shift: a[4],
                    pattern: a[5],
                    seed: get(&a, 6, 4) as u32,
                };
                if flags & 0xe0 != 0
                    || (flags & 16 != 0 && flags & 2 == 0)
                    || c.frames == 0
                    || c.frames > 128
                    || c.updates as usize > ROWS
                    || c.shift > 16
                    || c.pattern > 4
                    || a[14..].iter().any(|&v| v != 0)
                {
                    return 2;
                }
                self.source = c;
                self.bank_mask = get(&a, 10, 4) as u32;
                if self.bank_mask == 0 {
                    self.bank_mask = u32::MAX;
                }
                self.reductions = 0;
                self.compute_reads = 0;
                self.grid.fill(0);
                self.last = [Stats::default(); REGIONS];
                self.high = 0;
                self.epoch = 0;
                self.trace = 0;
                self.cycles = 0;
                self.verification = 0;
                self.accepted = 0;
                self.changed = 0;
                self.emitted = 0;
                self.errors = 0;
                self.first_bad = 255;
                for f in 0..c.frames as usize {
                    let mut dirty = [false; BANKS];
                    for i in 0..c.limit() {
                        let row = address(c, f, i);
                        for (b, dirty_bank) in dirty.iter_mut().enumerate() {
                            if self.bank_mask & (1 << b) == 0 {
                                continue;
                            }
                            let at = b * ROWS + row;
                            let v = value(c, f, i, b, row, self.grid[at]);
                            *dirty_bank |= v != self.grid[at];
                            self.changed += u64::from(v != self.grid[at]);
                            self.grid[at] = v;
                            self.accepted += 1;
                        }
                    }
                    let work = if flags & 1 != 0 {
                        32
                    } else {
                        dirty
                            .iter()
                            .zip(self.maps)
                            .filter(|(d, m)| **d && *m != 0)
                            .count() as u64
                    };
                    self.reductions += work;
                    let scan = if flags & 2 != 0 && flags & 16 == 0 {
                        c.limit() as u64 + 2
                    } else {
                        3 * c.limit() as u64
                    };
                    let ticks = scan + 17 + work;
                    self.cycles += ticks;
                    self.compute_reads += if flags & 8 != 0 {
                        (ticks * 32) as u32
                    } else {
                        c.limit() as u32 * self.bank_mask.count_ones()
                    };
                    self.verification += if flags & 16 != 0 {
                        2 * ROWS as u64 + 2
                    } else {
                        ROWS as u64 + 2
                    };
                    self.publish(false);
                }
                if flags & 4 != 0 {
                    self.errors = 1;
                    self.first_bad = 0;
                }
            }
            9 => {
                if flags != 0 || a[2..].iter().any(|&v| v != 0) {
                    return 2;
                }
                let address = get(&a, 0, 2) as usize;
                self.read_address = address as u16;
                self.read_value = self.grid[address];
            }
            _ => return 2,
        }
        0
    }
    pub fn reply(&self, seq: u8, op: u8, status: u8) -> [u8; 640] {
        let mut p = [0; 640];
        p[..7].copy_from_slice(&[b'M', b'C', b'P', b'4', seq, op, status]);
        for (o, v, w) in [
            (8, self.epoch as u64, 4),
            (12, self.generation as u64, 4),
            (16, self.cycles, 8),
            (24, self.verification, 8),
            (32, self.accepted, 8),
            (40, self.changed, 8),
            (48, self.reductions, 8),
            (56, self.compute_reads as u64, 4),
            (60, self.trace as u64, 4),
            (64, self.emitted, 8),
            (72, self.events as u64, 2),
            (74, self.rising as u64, 2),
            (76, self.falling as u64, 2),
            (78, self.errors as u64, 2),
            (80, self.read_value as u64, 2),
            (82, self.read_address as u64, 2),
            (84, self.source.seed as u64, 4),
            (88, self.source.frames as u64, 2),
            (90, self.source.updates as u64, 2),
            (92, self.source.pattern as u64, 1),
            (93, self.source.shift as u64, 1),
            (94, self.source.flags as u64, 1),
            (95, self.first_bad as u64, 1),
            (620, self.high as u64, 2),
            (624, self.bank_mask as u64, 4),
        ] {
            put(&mut p, o, v, w);
        }
        for (r, s) in self.last.iter().enumerate() {
            let o = 96 + 32 * r;
            put(&mut p, o, s.sum, 8);
            put(&mut p, o + 8, s.square, 8);
            put(&mut p, o + 16, s.nz as u64, 4);
            put(&mut p, o + 20, s.cells as u64, 4);
            put(&mut p, o + 24, self.thresholds[r], 8);
        }
        let modes = self
            .rules
            .iter()
            .enumerate()
            .fold(0u64, |x, (r, &m)| x | ((m as u64) << (r * 2)));
        put(&mut p, 616, modes, 4);
        let c = crc(&p[..638]);
        put(&mut p, 638, c as u64, 2);
        p
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn crc_vector() {
        assert_eq!(crc(b"123456789"), 0x29b1);
    }
    #[test]
    fn address_visits_every_row() {
        let c = Run {
            flags: 0,
            frames: 1,
            updates: 0,
            shift: 0,
            pattern: 1,
            seed: 19,
        };
        let mut seen = vec![false; ROWS];
        for i in 0..ROWS {
            let a = address(c, 0, i);
            assert!(!seen[a]);
            seen[a] = true;
        }
    }
    #[test]
    fn maximum_and_zero() {
        let mut m = Oracle::default();
        m.maps.fill(0xffff);
        let c = Run {
            flags: 2,
            frames: 1,
            updates: 0,
            shift: 0,
            pattern: 2,
            seed: 0,
        };
        assert_eq!(m.execute(8, 2, run_args(c)), 0);
        assert_eq!(m.last[0].sum, 0xffff0000);
        assert_eq!(m.last[0].square, 0xfffe00010000);
        let c = Run { frames: 2, ..c };
        m.execute(8, 2, run_args(c));
        assert_eq!(m.last[0].sum, 0);
        assert_eq!(m.last[0].nz, 0);
    }
    #[test]
    fn zero_frames_skip_reductions_and_clock_controls_preserve_results() {
        let mut dirty = Oracle::default();
        dirty.maps.fill(u16::MAX);
        let c = Run {
            flags: 0,
            frames: 4,
            updates: 16,
            shift: 0,
            pattern: 3,
            seed: 0,
        };
        dirty.execute(8, 0, run_args(c));
        assert_eq!(dirty.reductions, 0);
        assert_eq!(dirty.cycles, 260);
        assert_eq!(dirty.compute_reads, 2048);
        let mut full = Oracle::default();
        full.maps.fill(u16::MAX);
        full.execute(8, 1, run_args(Run { flags: 1, ..c }));
        assert_eq!(full.reductions, 128);
        assert_eq!(full.cycles, 388);
        assert_eq!(full.last, dirty.last);
        assert_eq!(full.trace, dirty.trace);
        let mut ungated = Oracle::default();
        ungated.maps.fill(u16::MAX);
        ungated.execute(8, 8, run_args(Run { flags: 8, ..c }));
        assert_eq!(ungated.cycles, dirty.cycles);
        assert_eq!(ungated.compute_reads, 8320);
        assert_eq!(ungated.last, dirty.last);
    }
    #[test]
    fn inactive_banks_and_configuration_dependencies() {
        let mut m = Oracle::default();
        let c = Run {
            flags: 2,
            frames: 4,
            updates: 32,
            shift: 0,
            pattern: 1,
            seed: 0x1234,
        };
        let mut a = run_args(c);
        put(&mut a, 10, 1, 4);
        assert_eq!(m.execute(8, 2, a), 0);
        assert_eq!(m.accepted, 128);
        assert_eq!(m.reductions, 0);
        assert!(m.grid[..ROWS].iter().any(|&v| v != 0));
        assert!(m.grid[ROWS..].iter().all(|&v| v == 0));
        let mut map = [0; 16];
        put(&mut map, 1, 65535, 2);
        m.execute(2, 0, map);
        assert_eq!(m.reductions, 32);
        let sum = m.last[0].sum;
        assert!(sum > 0);
        let mut rule = [0; 16];
        rule[1] = 3;
        put(&mut rule, 2, sum + 1, 8);
        m.execute(3, 0, rule);
        assert_eq!(m.reductions, 0);
        assert_eq!(m.high & 1, 0);
        assert_eq!(m.falling & 1, 1);
        rule[10] = 1;
        let before = m.reply(0, 0, 0);
        assert_eq!(m.execute(3, 0, rule), 2);
        assert_eq!(m.reply(0, 0, 0), before);
    }
    #[test]
    fn streaming_snapshot_preserves_state_and_has_bounded_fill_and_drain() {
        for beats in [1u16, 2, 3, 17, 2047, 2048] {
            let mut fast = Oracle::default();
            fast.maps.fill(u16::MAX);
            let mut slow = fast.clone();
            let c = Run {
                flags: 2,
                frames: 3,
                updates: beats,
                shift: 0,
                pattern: 1,
                seed: 0x1234,
            };
            fast.execute(8, 2, run_args(c));
            slow.execute(8, 18, run_args(Run { flags: 18, ..c }));
            assert_eq!(fast.grid, slow.grid);
            assert_eq!(fast.last, slow.last);
            assert_eq!(fast.trace, slow.trace);
            assert_eq!(fast.emitted, slow.emitted);
            assert_eq!(fast.accepted, slow.accepted);
            assert_eq!(fast.changed, slow.changed);
            assert_eq!(slow.cycles - fast.cycles, 3 * (2 * beats as u64 - 2));
            assert_eq!(fast.compute_reads, slow.compute_reads);
            assert_eq!(fast.verification, 3 * (ROWS as u64 + 2));
            assert_eq!(slow.verification, 3 * (2 * ROWS as u64 + 2));
        }
        let mut m = Oracle::default();
        let before = m.reply(0, 0, 0);
        for flags in [16u8, 34] {
            let c = Run {
                flags,
                frames: 1,
                updates: 1,
                shift: 0,
                pattern: 1,
                seed: 0,
            };
            assert_eq!(m.execute(8, flags, run_args(c)), 2);
            assert_eq!(m.reply(0, 0, 0), before);
        }
    }
}
