mod bench;
mod model;
#[cfg(windows)]
mod serial;
use model::*;
#[cfg(windows)]
use std::io::Read;
use std::{
    fs::File,
    io::{BufWriter, Write},
};
pub fn cases() -> Vec<Run> {
    let mut result = Vec::new();
    for (flags, frames, updates, shift, pattern) in [
        (0, 8, 1, 0, 1),
        (0, 8, 32, 0, 1),
        (2, 8, 0, 10, 1),
        (2, 4, 0, 0, 1),
        (2, 4, 0, 0, 0),
        (2, 4, 0, 0, 3),
        (0, 4, 32, 0, 4),
        (2, 4, 0, 0, 2),
    ] {
        result.push(Run {
            flags,
            frames,
            updates,
            shift,
            pattern,
            seed: 0x1234,
        });
    }
    result
}
pub fn membership(bank: usize, fanout: usize) -> u16 {
    (0..fanout).fold(0, |m, i| m | (1 << ((bank + i) % 16)))
}
fn hex(bytes: &[u8]) -> String {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    let mut result = String::with_capacity(bytes.len() * 2);
    for &b in bytes {
        result.push(char::from(HEX[(b >> 4) as usize]));
        result.push(char::from(HEX[(b & 15) as usize]));
    }
    result
}
struct Harness {
    model: Oracle,
    count: usize,
    fixtures: Option<BufWriter<File>>,
    raw: Option<BufWriter<File>>,
    #[cfg(windows)]
    port: Option<File>,
}
impl Harness {
    fn send(&mut self, op: u8, flags: u8, args: [u8; 16], corrupt: bool) {
        let seq = self.count as u8;
        let mut cmd = command(op, flags, args, seq);
        let status = if corrupt {
            cmd[22] ^= 1;
            1
        } else {
            self.model.execute(op, flags, args)
        };
        let expected = self.model.reply(seq, op, status);
        if let Some(f) = self.fixtures.as_mut() {
            writeln!(
                f,
                "{} {}",
                hex(&cmd.iter().rev().copied().collect::<Vec<_>>()),
                hex(&expected[..638].iter().rev().copied().collect::<Vec<_>>())
            )
            .unwrap();
        }
        #[cfg(windows)]
        if let Some(port) = self.port.as_mut() {
            let begin = std::time::Instant::now();
            port.write_all(&cmd).unwrap();
            port.flush().unwrap();
            let mut actual = [0; 640];
            port.read_exact(&mut actual).unwrap();
            let wall = begin.elapsed().as_secs_f64();
            if let Some(raw) = self.raw.as_mut() {
                writeln!(
                    raw,
                    "{{\"request\":\"{}\",\"response\":\"{}\",\"wall_seconds\":{wall:.9}}}",
                    hex(&cmd),
                    hex(&actual)
                )
                .unwrap();
                raw.flush().unwrap();
            }
            assert_eq!(
                crc(&actual[..638]),
                get(&actual, 638, 2) as u16,
                "Response CRC"
            );
            for i in 0..640 {
                assert_eq!(
                    actual[i], expected[i],
                    "command {} op {op} byte {i}",
                    self.count
                );
            }
            if op == 8 && status == 0 {
                println!(
                    "RUN_PASS command={} flags={flags} frames={} cycles={} errors={}",
                    self.count, self.model.source.frames, self.model.cycles, self.model.errors
                );
            }
        }
        self.count += 1;
    }
    fn plain(&mut self, op: u8, flags: u8, args: [u8; 16]) {
        self.send(op, flags, args, false);
    }
    fn long_campaign(&mut self) {
        self.plain(1, 0, [0; 16]);
        for b in 0..BANKS {
            let mut a = [0; 16];
            a[0] = b as u8;
            a[1..3].copy_from_slice(&0xffffu16.to_le_bytes());
            self.plain(2, 0, a);
        }
        for r in 0..REGIONS {
            let mut a = [0; 16];
            a[0] = r as u8;
            a[1] = 3;
            put(&mut a, 2, (r as u64 + 1) * 200000, 8);
            self.plain(3, 0, a);
        }
        for (flags, shift, pattern, seed) in [
            (2, 16, 1, 0x87654321),
            (0, 0, 1, 0xdeadbeef),
            (2, 0, 2, 0xffa500a5),
            (0, 0, 4, 0x8000ffff),
        ] {
            let c = Run {
                flags,
                frames: 128,
                updates: 0,
                shift,
                pattern,
                seed,
            };
            self.plain(8, flags, run_args(c));
            self.plain(0, 0, [0; 16]);
        }
        self.plain(1, 0, [0; 16]);
    }
    fn campaign(&mut self) {
        self.plain(1, 0, [0; 16]);
        self.plain(0, 0, [0; 16]);
        let mut a = [0; 16];
        put(&mut a, 0, 5000, 2);
        put(&mut a, 2, 60000, 2);
        self.plain(6, 0, a);
        let mut map = [0; 16];
        map[0] = 2;
        put(&mut map, 1, 65535, 2);
        self.plain(2, 0, map);
        for threshold in [60001, 60000] {
            let mut rule = [0; 16];
            rule[1] = 3;
            put(&mut rule, 2, threshold, 8);
            self.plain(3, 0, rule);
        }
        self.plain(6, 0, a);
        put(&mut a, 2, 0, 2);
        self.plain(6, 0, a);
        put(&mut map, 1, 0, 2);
        self.plain(2, 0, map);
        self.plain(0, 0, [0; 16]);
        for fanout in [1, 4, 16] {
            self.plain(1, 0, [0; 16]);
            for b in 0..BANKS {
                let mut a = [0; 16];
                a[0] = b as u8;
                a[1..3].copy_from_slice(&membership(b, fanout).to_le_bytes());
                self.plain(2, 0, a);
            }
            for r in 0..REGIONS {
                let mut a = [0; 16];
                a[0] = r as u8;
                a[1] = 3;
                put(&mut a, 2, (r as u64 + 1) * 200000, 8);
                self.plain(3, 0, a);
            }
            for _ in 0..2 {
                for c in cases() {
                    self.plain(8, c.flags, run_args(c));
                    self.plain(0, 0, [0; 16]);
                }
            }
            // Reconfigure retained, nonzero memory and verify exact fresh publications.
            let mut a = [0; 16];
            a[0] = 31;
            a[1] = 0x55;
            a[2] = 0xaa;
            self.plain(2, 0, a);
            for address in [0u16, 1, 2047, 2048, 32767, 65535] {
                for value in [u16::MAX, 0] {
                    let mut a = [0; 16];
                    put(&mut a, 0, address as u64, 2);
                    put(&mut a, 2, value as u64, 2);
                    self.plain(6, 0, a);
                }
            }
        }
        // Dirty/full summaries and gated/ungated input paths must preserve exact publications.
        for mask in [1u32, 0x80000000, 0x01010101, 0x55555555] {
            for mode in [2u8, 3, 10, 11] {
                let c = Run {
                    flags: mode,
                    frames: 4,
                    updates: 32,
                    shift: 0,
                    pattern: 1,
                    seed: 0x76543210,
                };
                let mut a = run_args(c);
                put(&mut a, 10, mask as u64, 4);
                self.plain(8, mode, a);
                self.plain(0, 0, [0; 16]);
            }
        }
        for pattern in [0u8, 1, 2, 3, 4] {
            for flags in [0u8, 1, 8, 9] {
                let c = Run {
                    flags,
                    frames: 4,
                    updates: 16,
                    shift: 0,
                    pattern,
                    seed: 0x2468,
                };
                self.plain(8, flags, run_args(c));
            }
        }
        // Snapshot-address replay distinguishes unchanged retained data from new addressed cells.
        for pattern in [0u8, 1, 2, 3, 4] {
            for flags in [2u8, 3, 10, 11] {
                let c = Run {
                    flags,
                    frames: 4,
                    updates: 16,
                    shift: 0,
                    pattern,
                    seed: 0x2468,
                };
                self.plain(8, flags, run_args(c));
            }
        }
        // Fill/drain, tails, lane masks and exact raw write-address placement in both paths.
        for beats in [1u16, 2, 3, 17, 2047, 2048] {
            for (pattern, mask, bank) in [
                (1u8, u32::MAX, 0usize),
                (2, 0x80000000, 31),
                (4, 0x55555555, 0),
            ] {
                for flags in [2u8, 18] {
                    let c = Run {
                        flags,
                        frames: 3,
                        updates: beats,
                        shift: 0,
                        pattern,
                        seed: 0x13579bdf,
                    };
                    let mut a = run_args(c);
                    put(&mut a, 10, mask as u64, 4);
                    self.plain(8, flags, a);
                    for row in [beats as usize - 1, beats as usize % ROWS] {
                        let mut read = [0; 16];
                        put(&mut read, 0, (bank * ROWS + row) as u64, 2);
                        self.plain(9, 0, read);
                    }
                }
            }
        }
        // Bijective source plus directly returned raw cells, independent of aggregate fingerprints.
        let c = Run {
            flags: 2,
            frames: 1,
            updates: 0,
            shift: 0,
            pattern: 0,
            seed: 0x4d435055,
        };
        self.plain(8, c.flags, run_args(c));
        let mut addresses = std::collections::BTreeSet::new();
        for b in 0..BANKS {
            addresses.insert((b * ROWS) as u16);
            addresses.insert((b * ROWS + ROWS - 1) as u16);
        }
        let mut rng = 0x56abcdefu32;
        for _ in 0..64 {
            rng = rng.wrapping_mul(1664525).wrapping_add(1013904223);
            addresses.insert((rng >> 8) as u16);
        }
        for address in addresses {
            let mut a = [0; 16];
            put(&mut a, 0, address as u64, 2);
            self.plain(9, 0, a);
        }
        for b in 0..BANKS {
            let address = (b * ROWS + (b * 61) % ROWS) as u16;
            for value in [1u16 << (b % 16), 0] {
                let mut a = [0; 16];
                put(&mut a, 0, address as u64, 2);
                put(&mut a, 2, value as u64, 2);
                self.plain(6, 0, a);
                let mut read = [0; 16];
                put(&mut read, 0, address as u64, 2);
                self.plain(9, 0, read);
            }
        }
        // Every bank's complete u16 peak, then zero; return-to-zero is not equivalent to static.
        for frames in [1, 2] {
            let c = Run {
                flags: 2,
                frames,
                updates: 0,
                shift: 0,
                pattern: 2,
                seed: 0,
            };
            self.plain(8, c.flags, run_args(c));
        }
        let c = Run {
            flags: 6,
            frames: 2,
            updates: 3,
            shift: 0,
            pattern: 1,
            seed: 0xbeef,
        };
        self.plain(8, c.flags, run_args(c));
        self.plain(1, 0, [0; 16]);
        for op in [0, 1, 2, 3, 6, 8, 255] {
            self.plain(op, 0x80, [0; 16]);
        }
        for flags in [16u8, 34] {
            let c = Run {
                flags,
                frames: 1,
                updates: 1,
                shift: 0,
                pattern: 1,
                seed: 0,
            };
            self.plain(8, flags, run_args(c));
        }
        self.send(1, 0, [0; 16], true);
        self.plain(0, 0, [0; 16]);
    }
}
#[cfg(windows)]
fn control(args: &[String]) {
    let mut a = [0; 16];
    let op = match args[1].as_str() {
        "--query" => 0,
        "--read" => {
            put(&mut a, 0, integer(&args[3], 65535), 2);
            9
        }
        "--write" => {
            put(&mut a, 0, integer(&args[3], 65535), 2);
            put(&mut a, 2, integer(&args[4], 65535), 2);
            6
        }
        "--map" => {
            a[0] = integer(&args[3], 31) as u8;
            put(&mut a, 1, integer(&args[4], 65535), 2);
            2
        }
        "--rule" => {
            a[0] = integer(&args[3], 15) as u8;
            a[1] = integer(&args[4], 3) as u8;
            put(&mut a, 2, integer(&args[5], u64::MAX), 8);
            3
        }
        _ => unreachable!(),
    };
    let mut port = serial::open(&args[2]).unwrap();
    port.write_all(&command(op, 0, a, 0)).unwrap();
    port.flush().unwrap();
    let mut q = [0; 640];
    port.read_exact(&mut q).unwrap();
    assert_eq!(&q[..4], b"MCP4");
    assert_eq!(crc(&q[..638]), get(&q, 638, 2) as u16);
    assert_eq!(&q[4..7], &[0, op, 0]);
    println!(
        "epoch={} generation={} events={:04x} rising={:04x} falling={:04x} errors={} read[{}]={}",
        get(&q, 8, 4),
        get(&q, 12, 4),
        get(&q, 72, 2),
        get(&q, 74, 2),
        get(&q, 76, 2),
        get(&q, 78, 2),
        get(&q, 82, 2),
        get(&q, 80, 2)
    );
    for r in 0..16 {
        let at = 96 + r * 32;
        println!(
            "region={r} sum={} squares={} nonzero={} cells={} threshold={}",
            get(&q, at, 8),
            get(&q, at + 8, 8),
            get(&q, at + 16, 4),
            get(&q, at + 20, 4),
            get(&q, at + 24, 8)
        );
    }
}
#[cfg(windows)]
fn integer(text: &str, max: u64) -> u64 {
    let value = if let Some(hex) = text.strip_prefix("0x") {
        u64::from_str_radix(hex, 16)
    } else {
        text.parse()
    }
    .expect("unsigned decimal or 0x hexadecimal");
    assert!(value <= max, "argument out of range");
    value
}
fn main() {
    let args: Vec<_> = std::env::args().collect();
    match args.get(1).map(String::as_str) {
        #[cfg(windows)]
        Some("--query" | "--read" | "--write" | "--map" | "--rule") => control(&args),
        Some("--energy-load") => {
            bench::energy_load(args[2].parse().expect("seconds 1..60"), &args[3])
        }
        Some("--bench-packed") => bench::run(args.get(2).expect("output JSONL"), true),
        Some("--bench") => bench::run(args.get(2).expect("output JSONL"), false),
        Some("--long-fixtures") => {
            let mut h = Harness {
                model: Oracle::default(),
                count: 0,
                fixtures: Some(BufWriter::new(File::create(&args[2]).unwrap())),
                raw: None,
                #[cfg(windows)]
                port: None,
            };
            h.long_campaign();
            println!("LONG_FIXTURES_PASS commands={}", h.count);
        }
        Some("--fixtures") => {
            let mut h = Harness {
                model: Oracle::default(),
                count: 0,
                fixtures: Some(BufWriter::new(File::create(&args[2]).unwrap())),
                raw: None,
                #[cfg(windows)]
                port: None,
            };
            h.campaign();
            println!("FIXTURES_PASS commands={}", h.count);
        }
        #[cfg(windows)]
        Some("--long") => {
            let mut h = Harness {
                model: Oracle::default(),
                count: 0,
                fixtures: None,
                raw: Some(BufWriter::new(File::create(&args[3]).unwrap())),
                port: Some(serial::open(&args[2]).unwrap()),
            };
            h.long_campaign();
            println!("LONG_PHYSICAL_PASS commands={}", h.count);
        }
        #[cfg(windows)]
        Some("--hardware") => {
            let mut h = Harness {
                model: Oracle::default(),
                count: 0,
                fixtures: None,
                raw: Some(BufWriter::new(File::create(&args[3]).unwrap())),
                port: Some(serial::open(&args[2]).unwrap()),
            };
            h.campaign();
            println!("PHYSICAL_PASS commands={}", h.count);
        }
        _ => panic!("--fixtures FILE | --bench FILE | --hardware COM5 RAW_JSONL"),
    }
}
