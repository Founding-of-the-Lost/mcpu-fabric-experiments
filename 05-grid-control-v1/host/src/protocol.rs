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
#[derive(Clone, Debug)]
pub struct Command {
    pub op: u8,
    pub seq: u8,
    pub flags: u8,
    pub args: [u8; 16],
}
impl Command {
    pub fn new(op: u8) -> Self {
        Self {
            op,
            seq: 0,
            flags: 0,
            args: [0; 16],
        }
    }
    pub fn packet(&self) -> [u8; 24] {
        let mut b = [0; 24];
        b[..6].copy_from_slice(&[0xa5, 0x5a, 4, self.op, self.seq, self.flags]);
        b[6..22].copy_from_slice(&self.args);
        let c = crc(&b[2..22]);
        b[22..24].copy_from_slice(&c.to_le_bytes());
        b
    }
    pub fn tile(t: u8, mask: u16) -> Self {
        let mut c = Self::new(2);
        c.args[0] = t;
        c.args[1..3].copy_from_slice(&mask.to_le_bytes());
        c
    }
    pub fn rule(r: u8, mode: u8, threshold: u64) -> Self {
        let mut c = Self::new(3);
        c.args[0] = r;
        c.args[1] = mode;
        c.args[2..10].copy_from_slice(&threshold.to_le_bytes());
        c
    }
    pub fn write(a: u16, v: u16) -> Self {
        let mut c = Self::new(6);
        c.args[..2].copy_from_slice(&a.to_le_bytes());
        c.args[2..4].copy_from_slice(&v.to_le_bytes());
        c
    }
    pub fn run(flags: u8, frames: u16, updates: u16, shift: u8, pattern: u8, seed: u32) -> Self {
        let mut c = Self::new(8);
        c.flags = flags;
        c.args[..2].copy_from_slice(&frames.to_le_bytes());
        c.args[2..4].copy_from_slice(&updates.to_le_bytes());
        c.args[4] = shift;
        c.args[5] = pattern;
        c.args[6..10].copy_from_slice(&seed.to_le_bytes());
        c
    }
}
pub struct Reply(pub [u8; 640]);
impl Reply {
    pub fn validate(&self) {
        assert_eq!(&self.0[..4], b"MCG1");
        assert_eq!(
            crc(&self.0[..638]),
            u16::from_le_bytes([self.0[638], self.0[639]])
        );
        assert!(self.0[6] <= 4);
        assert!(self.0[7] <= 1);
        assert!(self.0[622..624].iter().all(|&v| v == 0));
        assert!(self.0[628..638].iter().all(|&v| v == 0));
    }
    pub fn compare(&self, expected: &Self) {
        self.validate();
        for i in 0..638 {
            if (608..616).contains(&i) {
                continue;
            }
            assert_eq!(
                self.0[i], expected.0[i],
                "reply mismatch byte {i}, opcode {}, sequence {}",
                self.0[5], self.0[4]
            );
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn crc_known() {
        assert_eq!(crc(b"123456789"), 0x29b1);
    }
    #[test]
    fn packet_crc() {
        let c = Command::run(2, 4, 16, 10, 1, 1729);
        let p = c.packet();
        assert_eq!(crc(&p[2..22]), u16::from_le_bytes([p[22], p[23]]));
    }
}
