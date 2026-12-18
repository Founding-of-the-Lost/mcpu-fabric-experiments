use crate::protocol::{Command, Reply};
pub const N: usize = 65536;
pub const R: usize = 16;
const _: () = assert!(N < (1usize << 17));
#[derive(Clone, Copy, Default, Debug, PartialEq, Eq)]
pub struct Stats {
    pub sum: u64,
    pub square: u64,
    pub nz: u32,
    pub cells: u32,
}
#[derive(Clone, Copy, Default, Debug)]
pub struct Rule {
    pub mode: u8,
    pub threshold: u64,
}
#[derive(Clone)]
pub struct Model {
    pub grid: Vec<u16>,
    pub maps: [u16; 256],
    pub shadow: [u16; 256],
    pub rules: [Rule; R],
    pub shadow_rules: [Rule; R],
    pub stats: [Stats; R],
    pub last: [Stats; R],
    pub high: u16,
    pub mask: u16,
    pub rising: u16,
    pub falling: u16,
    pub epoch: u32,
    pub version: u32,
    pub cycles: u64,
    pub verify: u64,
    pub accepted: u64,
    pub changed: u64,
    pub ops: u64,
    pub emitted: u64,
    pub errors: u16,
    pub first_bad: u8,
    pub grid_hash: u32,
    pub trace: u32,
    pub frame_hash: u32,
    pub open: bool,
    pub mode: u8,
    pub seed: u32,
    pub frames: u16,
    pub updates: u16,
    pub pattern: u8,
    pub shift: u8,
    pub read_value: u16,
    pub read_address: u16,
}
impl Default for Model {
    fn default() -> Self {
        Self {
            grid: vec![0; N],
            maps: [0; 256],
            shadow: [0; 256],
            rules: [Rule::default(); R],
            shadow_rules: [Rule::default(); R],
            stats: [Stats::default(); R],
            last: [Stats::default(); R],
            high: u16::MAX,
            mask: 0,
            rising: 0,
            falling: 0,
            epoch: 0,
            version: 0,
            cycles: 0,
            verify: 0,
            accepted: 0,
            changed: 0,
            ops: 0,
            emitted: 0,
            errors: 0,
            first_bad: 255,
            grid_hash: 0,
            trace: 0,
            frame_hash: 0,
            open: false,
            mode: 0,
            seed: 0,
            frames: 0,
            updates: 0,
            pattern: 0,
            shift: 0,
            read_value: 0,
            read_address: 0,
        }
    }
}
pub fn tile(a: usize) -> usize {
    ((a / 256) / 16) * 16 + (a % 256) / 16
}
pub fn source_address(
    frame: u16,
    index: usize,
    limit: usize,
    mode: u8,
    pattern: u8,
    seed: u32,
) -> u16 {
    if mode & 2 != 0 {
        index as u16
    } else if pattern == 4 {
        seed as u16
    } else {
        ((frame as u32 * limit as u32 + index as u32)
            .wrapping_mul(40503)
            .wrapping_add(seed & 65535)) as u16
    }
}
#[derive(Clone, Copy)]
pub struct SourceConfig {
    pub mode: u8,
    pub pattern: u8,
    pub shift: u8,
    pub seed: u32,
}
pub fn source_value(a: u16, old: u16, frame: u16, index: usize, config: SourceConfig) -> u16 {
    let SourceConfig {
        mode,
        pattern,
        shift,
        seed,
    } = config;
    let base = a.wrapping_mul(17) ^ seed as u16;
    match pattern {
        0 => base,
        1 => {
            let m = (1u32 << shift) - 1;
            if mode & 2 == 0 || (a as u32 & m) == (frame as u32 & m) {
                base.wrapping_add((frame + 1).wrapping_mul(31))
            } else {
                old
            }
        }
        2 => {
            if frame & 1 == 0 {
                u16::MAX
            } else {
                0
            }
        }
        3 => 0,
        4 => {
            if index & 1 == 0 {
                0
            } else {
                u16::MAX
            }
        }
        _ => panic!("invalid pattern"),
    }
}
impl Model {
    pub fn full_reference(&self) -> [Stats; R] {
        // Region-first rectangular traversal, independent from the update address-to-tile path.
        let mut result = [Stats::default(); R];
        for (r, out) in result.iter_mut().enumerate() {
            for t in 0..256 {
                if self.maps[t] & (1 << r) == 0 {
                    continue;
                }
                let row = (t / 16) * 16;
                let col = (t % 16) * 16;
                for y in row..row + 16 {
                    for &v in &self.grid[y * 256 + col..y * 256 + col + 16] {
                        out.sum += v as u64;
                        out.square += (v as u64) * (v as u64);
                        out.nz += u32::from(v != 0);
                        out.cells += 1;
                    }
                }
            }
        }
        result
    }
    pub fn reset_metrics(&mut self) {
        self.cycles = 0;
        self.verify = 0;
        self.accepted = 0;
        self.changed = 0;
        self.ops = 0;
        self.emitted = 0;
        self.errors = 0;
        self.first_bad = 255;
        self.trace = 0;
        self.frame_hash = 0;
        self.mask = 0;
        self.rising = 0;
        self.falling = 0;
    }
    pub fn update(&mut self, a: u16, value: u16, incremental: bool) {
        self.accepted += 1;
        let old = self.grid[a as usize];
        if old == value {
            return;
        }
        self.changed += 1;
        self.grid[a as usize] = value;
        if incremental {
            let mut mask = self.maps[tile(a as usize)];
            self.ops += mask.count_ones() as u64;
            while mask != 0 {
                let r = mask.trailing_zeros() as usize;
                mask &= mask - 1;
                let s = &mut self.stats[r];
                s.sum = (s.sum as i64 + value as i64 - old as i64) as u64;
                s.square = (s.square as i64 + (value as i64) * (value as i64)
                    - (old as i64) * (old as i64)) as u64;
                s.nz = (s.nz as i64 + i64::from(value != 0) - i64::from(old != 0)) as u32;
            }
        }
    }
    pub fn publish(&mut self, config: bool) {
        if !config {
            self.epoch += 1;
            self.cycles += 17;
        }
        self.mask = 0;
        self.rising = 0;
        self.falling = 0;
        self.frame_hash = 0;
        for r in 0..R {
            let s = self.stats[r];
            let high = s.sum >= self.rules[r].threshold;
            let was = self.high & (1 << r) != 0;
            let changed = s.sum != self.last[r].sum
                || s.square != self.last[r].square
                || s.nz != self.last[r].nz;
            if config
                || (self.rules[r].mode & 1 != 0 && changed)
                || (self.rules[r].mode & 2 != 0 && high != was)
            {
                self.mask |= 1 << r;
                self.emitted += 1;
            }
            if config {
                if high {
                    self.rising |= 1 << r;
                }
            } else if self.rules[r].mode & 2 != 0 {
                if high && !was {
                    self.rising |= 1 << r;
                }
                if !high && was {
                    self.falling |= 1 << r;
                }
            }
            if high {
                self.high |= 1 << r;
            } else {
                self.high &= !(1 << r);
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
            self.frame_hash = self.frame_hash.rotate_left(5) ^ fold;
            self.last[r] = s;
        }
        let expected = self.full_reference();
        for (r, s) in expected.iter().enumerate() {
            if *s != self.stats[r] {
                self.errors += 1;
                if self.first_bad == 255 {
                    self.first_bad = r as u8;
                }
            }
        }
        self.grid_hash = 0;
        for (a, &v) in self.grid.iter().enumerate() {
            self.grid_hash = self.grid_hash.rotate_left(7) ^ ((a as u32) << 16 | v as u32);
        }
        self.verify += 196625;
    }
    fn fresh_data(&mut self) {
        self.grid.fill(0);
        self.epoch = 0;
        self.reset_metrics();
        self.high = 0;
        for r in 0..R {
            self.stats[r] = Stats {
                cells: self.stats[r].cells,
                ..Stats::default()
            };
            self.last[r] = self.stats[r];
            if self.rules[r].threshold == 0 {
                self.high |= 1 << r;
            }
        }
    }
    pub fn execute(&mut self, c: &Command) -> u8 {
        let op = c.op;
        let a = &c.args;
        let zero = |start: usize| a[start..].iter().all(|&v| v == 0);
        let flags = c.flags;
        match op {
            0 => {
                if flags != 0 || !zero(0) {
                    return 2;
                }
            }
            1 => {
                if flags != 0 || !zero(0) {
                    return 2;
                }
                *self = Self::default();
            }
            2 => {
                if flags != 0 || !zero(3) {
                    return 2;
                }
                if self.open {
                    return 3;
                }
                self.shadow[a[0] as usize] = u16::from_le_bytes([a[1], a[2]]);
            }
            3 => {
                if flags != 0 || a[0] >= 16 || a[1] > 3 || !zero(10) {
                    return 2;
                }
                if self.open {
                    return 3;
                }
                self.shadow_rules[a[0] as usize] = Rule {
                    mode: a[1],
                    threshold: u64::from_le_bytes(a[2..10].try_into().unwrap()),
                };
            }
            4 => {
                if flags != 0 || !zero(0) {
                    return 2;
                }
                if self.open {
                    return 3;
                }
                self.maps = self.shadow;
                self.rules = self.shadow_rules;
                self.version += 1;
                self.reset_metrics();
                self.stats = self.full_reference();
                self.publish(true);
            }
            5 => {
                if flags != 0 || !zero(0) {
                    return 2;
                }
                if self.open {
                    return 3;
                }
                self.open = true;
                self.reset_metrics();
                self.mode = 0;
                self.seed = 0;
                self.frames = 0;
                self.updates = 0;
                self.pattern = 0;
                self.shift = 0;
            }
            6 => {
                if flags != 0 || !zero(4) {
                    return 2;
                }
                if !self.open {
                    return 3;
                }
                let addr = u16::from_le_bytes([a[0], a[1]]);
                let v = u16::from_le_bytes([a[2], a[3]]);
                self.update(addr, v, true);
                self.cycles += 4;
            }
            7 => {
                if flags != 0 || !zero(0) {
                    return 2;
                }
                if !self.open {
                    return 3;
                }
                self.publish(false);
                self.open = false;
            }
            8 => {
                let frames = u16::from_le_bytes([a[0], a[1]]);
                let updates = u16::from_le_bytes([a[2], a[3]]);
                if flags > 7 || frames == 0 || frames > 128 || a[4] > 16 || a[5] > 4 || !zero(10) {
                    return 2;
                }
                if self.open {
                    return 3;
                }
                self.fresh_data();
                self.mode = flags;
                self.frames = frames;
                self.updates = updates;
                self.shift = a[4];
                self.pattern = a[5];
                self.seed = u32::from_le_bytes(a[6..10].try_into().unwrap());
                let limit = if flags & 2 != 0 || updates == 0 {
                    N
                } else {
                    updates as usize
                };
                for frame in 0..frames {
                    let changed = self.changed;
                    for i in 0..limit {
                        let addr = source_address(frame, i, limit, flags, self.pattern, self.seed);
                        let value = source_value(
                            addr,
                            self.grid[addr as usize],
                            frame,
                            i,
                            SourceConfig {
                                mode: flags,
                                pattern: self.pattern,
                                shift: self.shift,
                                seed: self.seed,
                            },
                        );
                        self.update(addr, value, flags & 1 == 0);
                    }
                    self.cycles += limit as u64 * 4;
                    if flags & 1 != 0 && self.changed != changed {
                        self.cycles += 196609;
                        self.stats = self.full_reference();
                        for (addr, &v) in self.grid.iter().enumerate() {
                            if v != 0 {
                                self.ops += self.maps[tile(addr)].count_ones() as u64;
                            }
                        }
                    }
                    if flags & 4 != 0 && frame + 1 == frames {
                        self.stats[0].sum ^= 1;
                    }
                    self.publish(false);
                }
            }
            9 => {
                if flags != 0 || !zero(2) {
                    return 2;
                }
                self.read_address = u16::from_le_bytes([a[0], a[1]]);
                self.read_value = self.grid[self.read_address as usize];
            }
            _ => return 2,
        }
        0
    }
    pub fn reply(&self, c: &Command, status: u8) -> Reply {
        let mut b = [0u8; 640];
        b[..4].copy_from_slice(b"MCG1");
        b[4] = c.seq;
        b[5] = c.op;
        b[6] = status;
        b[7] = u8::from(self.open);
        fn u16b(b: &mut [u8], p: usize, v: u16) {
            b[p..p + 2].copy_from_slice(&v.to_le_bytes());
        }
        fn u32b(b: &mut [u8], p: usize, v: u32) {
            b[p..p + 4].copy_from_slice(&v.to_le_bytes());
        }
        fn u64b(b: &mut [u8], p: usize, v: u64) {
            b[p..p + 8].copy_from_slice(&v.to_le_bytes());
        }
        u32b(&mut b, 8, self.epoch);
        u32b(&mut b, 12, self.version);
        u64b(&mut b, 16, self.cycles);
        u64b(&mut b, 24, self.verify);
        u64b(&mut b, 32, self.accepted);
        u64b(&mut b, 40, self.changed);
        u64b(&mut b, 48, self.ops);
        u32b(&mut b, 56, self.grid_hash);
        u32b(&mut b, 60, self.trace);
        u64b(&mut b, 64, self.emitted);
        u16b(&mut b, 72, self.mask);
        u16b(&mut b, 74, self.rising);
        u16b(&mut b, 76, self.falling);
        u16b(&mut b, 78, self.errors);
        u16b(&mut b, 80, self.read_value);
        u16b(&mut b, 82, self.read_address);
        u32b(&mut b, 84, self.seed);
        u16b(&mut b, 88, self.frames);
        u16b(&mut b, 90, self.updates);
        b[92] = self.pattern;
        b[93] = self.shift;
        b[94] = self.mode;
        b[95] = self.first_bad;
        let mut rules = 0u32;
        for r in 0..R {
            let p = 96 + r * 32;
            let s = self.last[r];
            u64b(&mut b, p, s.sum);
            u64b(&mut b, p + 8, s.square);
            u32b(&mut b, p + 16, s.nz);
            u32b(&mut b, p + 20, s.cells);
            u64b(&mut b, p + 24, self.rules[r].threshold);
            rules |= (self.rules[r].mode as u32) << (r * 2);
        }
        u32b(&mut b, 616, rules);
        u16b(&mut b, 620, self.high);
        u32b(&mut b, 624, self.frame_hash);
        let crc = crate::protocol::crc(&b[..638]);
        u16b(&mut b, 638, crc);
        Reply(b)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn incremental_matches_region_first_oracle() {
        let mut m = Model::default();
        for t in 0..256 {
            m.maps[t] = (1u16 << (t % 16)) | 0x8001;
        }
        m.stats = m.full_reference();
        for (a, v) in [
            (0, 65535),
            (65535, 65535),
            (0, 0),
            (4096, 17),
            (4096, 17),
            (255, 1),
            (256, 0),
            (4096, 0),
        ] {
            m.update(a, v, true);
            assert_eq!(m.stats, m.full_reference());
        }
    }
    #[test]
    fn input_generator_wraps_and_preserves_unselected() {
        assert_eq!(
            source_value(
                3,
                27,
                0,
                0,
                SourceConfig {
                    mode: 2,
                    pattern: 1,
                    shift: 16,
                    seed: 0
                }
            ),
            27
        );
        assert_eq!(source_address(0, 1, 2, 0, 4, 65535), 65535);
        assert_eq!(
            source_value(
                0,
                0,
                0,
                1,
                SourceConfig {
                    mode: 0,
                    pattern: 4,
                    shift: 0,
                    seed: 0
                }
            ),
            65535
        );
    }
    #[test]
    fn maximum_bounds_fit() {
        let x = u16::MAX as u64;
        assert!(x * (N as u64) <= u32::MAX as u64);
        assert!(x * x * (N as u64) < (1u64 << 48));
    }
}
