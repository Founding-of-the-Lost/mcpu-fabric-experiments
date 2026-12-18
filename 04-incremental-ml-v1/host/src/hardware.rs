use std::{
    fs::File,
    io::{Read, Write},
    thread,
    time::{Duration, Instant},
};
fn crc(bytes: &[u8]) -> u16 {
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
fn word(b: &[u8], p: usize) -> u32 {
    u32::from_le_bytes(b[p..p + 4].try_into().unwrap())
}
fn query(f: &mut File) -> [u8; 64] {
    f.write_all(&[0x80]).expect("query write");
    let mut b = [0; 64];
    f.read_exact(&mut b).expect("summary read");
    assert_eq!(&b[..4], b"MCL1");
    assert_eq!(crc(&b[..62]), u16::from_le_bytes([b[62], b[63]]));
    assert!(b[5] <= 1);
    assert_eq!(word(&b, 44), 0x17290325);
    assert!(b[52..62].iter().all(|&v| v == 0));
    b
}
pub fn run(port: &str) {
    let mut f = crate::serial::open(port).expect("open board serial");
    // Cycle/count fixtures originate in the complete RTL replay checked by the independent Rust model.
    let cases = [
        (
            0,
            1797,
            [5178301u64, 5810357],
            [[1879552, 439150], [2170432, 493050]],
            0,
            1722,
            0x52557ec3,
        ),
        (
            1797,
            128,
            [20654, 20622],
            [[1120, 230], [1120, 230]],
            127,
            128,
            0,
        ),
        (
            1925,
            256,
            [1028276, 191984],
            [[414560, 61050], [9120, 52440]],
            0,
            0,
            0x7aae14ce,
        ),
        (
            2181,
            520,
            [495444, 245224],
            [[133600, 56760], [15232, 54210]],
            258,
            0,
            0x459e0c22,
        ),
        (2701, 4, [11116, 15264], [[4096, 860], [6144, 950]], 0, 0, 0),
    ];
    let initial = query(&mut f);
    let mut seq = word(&initial, 48);
    for repeat in 0..3 {
        for (s, &(first, count, cycles, macs, hits, correct, fp)) in cases.iter().enumerate() {
            for order in 0..2 {
                let mode = if repeat % 2 == 0 { order } else { 1 - order };
                let command = (s * 2 + mode) as u8;
                f.write_all(&[command]).expect("start write");
                seq = seq.wrapping_add(1);
                let deadline = Instant::now() + Duration::from_secs(10);
                let b = loop {
                    thread::sleep(Duration::from_millis(500));
                    let b = query(&mut f);
                    assert_eq!(b[4], command);
                    assert_eq!(word(&b, 48), seq);
                    if b[5] == 0 {
                        break b;
                    }
                    assert!(Instant::now() < deadline, "board run timeout");
                };
                assert_eq!(u16::from_le_bytes([b[6], b[7]]) as u32, count);
                assert_eq!(
                    u64::from_le_bytes(b[8..16].try_into().unwrap()),
                    cycles[mode]
                );
                assert_eq!(word(&b, 16), macs[mode][0]);
                assert_eq!(word(&b, 20), macs[mode][1]);
                assert_eq!(word(&b, 24), hits);
                assert_eq!(word(&b, 28), 0);
                assert_eq!(word(&b, 32), correct);
                assert_eq!(word(&b, 36), fp);
                assert_eq!(u16::from_le_bytes([b[40], b[41]]) as u32, count);
                assert_eq!(u16::from_le_bytes([b[42], b[43]]) as u32, first);
                assert_eq!(query(&mut f), b, "snapshot changed");
                f.write_all(&[0x40]).unwrap();
                thread::sleep(Duration::from_millis(20));
                assert_eq!(query(&mut f), b, "unknown command altered state");
                print!("PASS repeat={repeat} scenario={s} mode={mode} cycles={} mac1={} mac2={} errors=0 raw=",cycles[mode],macs[mode][0],macs[mode][1]);
                for v in b {
                    print!("{v:02x}");
                }
                println!();
            }
        }
    }
    println!("ALL_PHYSICAL_RUNS_PASS runs=30");
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn standard_crc_vector() {
        assert_eq!(crc(b"123456789"), 0x29b1);
    }
}
