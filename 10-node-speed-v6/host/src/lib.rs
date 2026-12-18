//! Host interface for the synchronous MCPU node fabric. No imported expressions execute.
pub mod model;
#[cfg(windows)]
pub mod serial;
#[cfg(any(windows, test))]
use model::request;
use model::{crc, get};
use std::io;
#[derive(Debug, Clone)]
pub struct Reply {
    pub bytes: [u8; 160],
}
impl Reply {
    pub fn parse(bytes: [u8; 160], seq: u8, op: u8) -> io::Result<Self> {
        if &bytes[..4] != b"MCN6"
            || bytes[4] != seq
            || bytes[5] != op
            || bytes[7] != 9
            || crc(&bytes[..158]) != get(&bytes, 158, 2) as u16
            || bytes[44] > 16
            || get(&bytes, 141, 2) >= 2048
            || bytes[6] > 6
            || bytes[155..158].iter().any(|&b| b != 0)
        {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "invalid fabric reply",
            ));
        }
        Ok(Self { bytes })
    }
    pub fn status(&self) -> u8 {
        self.bytes[6]
    }
    pub fn queue_len(&self) -> u8 {
        self.bytes[44]
    }
    /// Values are only meaningful when their bit is set in this popped frame.
    pub fn entries(&self) -> impl Iterator<Item = (u8, u32)> + '_ {
        let mask = get(&self.bytes, 45, 2);
        (0..16)
            .filter(move |i| mask & (1 << i) != 0)
            .map(move |i| (i as u8, get(&self.bytes, 55 + i * 4, 4) as u32))
    }
    pub fn next_offset(&self) -> u16 {
        get(&self.bytes, 141, 2) as u16
    }
    pub fn remaining_ticks(&self) -> u16 {
        get(&self.bytes, 139, 2) as u16
    }
    pub fn completed_ticks(&self) -> u64 {
        get(&self.bytes, 16, 8)
    }
    pub fn frame_epoch(&self) -> u32 {
        get(&self.bytes, 47, 4) as u32
    }
    pub fn frame_generation(&self) -> u32 {
        get(&self.bytes, 51, 4) as u32
    }
}
#[cfg(windows)]
pub struct Client {
    port: std::fs::File,
    sequence: u8,
}
#[cfg(windows)]
impl Client {
    pub fn connect(port: &str) -> io::Result<Self> {
        Ok(Self {
            port: serial::open(port)?,
            sequence: 0,
        })
    }
    /// Execute all requested ticks, delivering queued frames and resuming the exact memory cursor.
    /// This method rejects diagnostic sink mode. Callback errors abort after already popped frames.
    pub fn execute_lossless<F>(
        &mut self,
        count: u16,
        flags: u8,
        step: u16,
        seed: u32,
        shift: u8,
        mut deliver: F,
    ) -> io::Result<Reply>
    where
        F: FnMut(&Reply) -> io::Result<()>,
    {
        if count == 0
            || flags >= 32
            || flags & 2 != 0
            || flags & 12 == 12
            || step >= 2048
            || shift >= 16
        {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "invalid lossless run",
            ));
        }
        let mut last = self.transact(0, 0, [0; 16])?;
        if last.status() != 0 {
            return Err(io::Error::new(io::ErrorKind::InvalidData, "query failed"));
        }
        while last.queue_len() > 0 {
            last = self.transact(8, 0, [0; 16])?;
            if last.status() != 0 {
                return Err(io::Error::new(io::ErrorKind::InvalidData, "pop failed"));
            }
            deliver(&last)?;
        }
        let mut left = count;
        let mut cursor = 0;
        while left > 0 {
            let before = last.completed_ticks();
            let mut a = [0; 16];
            model::put(&mut a, 0, left as u64, 2);
            model::put(&mut a, 2, step as u64, 2);
            model::put(&mut a, 4, seed as u64, 4);
            a[8] = shift;
            model::put(&mut a, 9, cursor, 2);
            last = self.transact(7, flags, a)?;
            let done = last.completed_ticks().wrapping_sub(before);
            if !matches!(last.status(), 0 | 5) || done == 0 || done > left as u64 {
                return Err(io::Error::new(
                    io::ErrorKind::InvalidData,
                    "invalid run progress",
                ));
            }
            left -= done as u16;
            cursor = last.next_offset() as u64;
            while last.queue_len() > 0 {
                last = self.transact(8, 0, [0; 16])?;
                if last.status() != 0 {
                    return Err(io::Error::new(io::ErrorKind::InvalidData, "pop failed"));
                }
                deliver(&last)?;
            }
        }
        Ok(last)
    }
    /// One outstanding transaction. Status 5 means a tick run stopped at a full queue;
    /// completed ticks remain committed. Pop frames before resuming the remainder.
    pub fn transact(&mut self, op: u8, flags: u8, args: [u8; 16]) -> io::Result<Reply> {
        use std::io::{Read, Write};
        let seq = self.sequence;
        self.sequence = self.sequence.wrapping_add(1);
        self.port.write_all(&request(op, flags, args, seq))?;
        self.port.flush()?;
        let mut b = [0; 160];
        self.port.read_exact(&mut b)?;
        Reply::parse(b, seq, op)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn reply_rejects_each_single_bit_error() {
        let mut m = model::Model::default();
        let p = request(0, 0, [0; 16], 17);
        let q = m.apply(&p);
        assert!(Reply::parse(q, 17, 0).is_ok());
        for bit in 0..1280 {
            let mut bad = q;
            bad[bit / 8] ^= 1 << (bit % 8);
            assert!(Reply::parse(bad, 17, 0).is_err(), "bit {bit}");
        }
    }
    #[test]
    fn prepared_values_follow_mask() {
        let mut q = model::Model::default().snapshot(0, 8, 0);
        model::put(&mut q, 45, 0x8001, 2);
        model::put(&mut q, 55, 17, 4);
        model::put(&mut q, 115, 99, 4);
        let c = crc(&q[..158]);
        model::put(&mut q, 158, c as u64, 2);
        assert_eq!(
            Reply::parse(q, 0, 8).unwrap().entries().collect::<Vec<_>>(),
            vec![(0, 17), (15, 99)]
        );
    }
    #[test]
    fn valid_crc_cannot_hide_illegal_metadata() {
        for (offset, value) in [(44, 17), (142, 8), (155, 1), (7, 10), (6, 7)] {
            let mut q = model::Model::default().snapshot(3, 0, 0);
            q[offset] = value;
            let c = crc(&q[..158]);
            model::put(&mut q, 158, c as u64, 2);
            assert!(Reply::parse(q, 3, 0).is_err());
        }
    }
}
