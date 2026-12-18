mod audit;
mod onchip;
use std::hint::black_box;
use std::io::{self, Read, Write};
use std::time::{Duration, Instant};

#[derive(Clone, Debug)]
struct Item {
    address: u8,
    values: [u32; 8],
}
#[derive(Clone, Debug, PartialEq, Eq)]
struct Event {
    index: u8,
    address: u8,
    lanes: Vec<(u8, u32)>,
}
#[derive(Debug)]
struct Reply {
    seq: u8,
    status: u8,
    accepted: u8,
    events: Vec<Event>,
    bytes: usize,
}
fn invalid(message: &str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, message)
}
fn crc(bytes: &[u8]) -> u16 {
    bytes.iter().fold(0xffffu16, |mut c, b| {
        c ^= u16::from(*b) << 8;
        for _ in 0..8 {
            c = if c & 0x8000 == 0 {
                c << 1
            } else {
                (c << 1) ^ 0x1021
            };
        }
        c
    })
}
fn append_crc(bytes: &mut Vec<u8>) {
    let c = crc(&bytes[2..]);
    bytes.extend(c.to_le_bytes());
}
fn frame(seq: u8, reset: bool, bypass: bool, mask: u32, items: &[Item]) -> Vec<u8> {
    assert!(!items.is_empty() && items.len() <= 32);
    let mut bytes = vec![
        0xa5,
        0x5a,
        2,
        1,
        seq,
        u8::from(reset) | (u8::from(bypass) << 1),
    ];
    bytes.extend(mask.to_le_bytes());
    bytes.push(items.len() as u8);
    for item in items {
        bytes.push(item.address);
        for value in item.values {
            bytes.extend(value.to_le_bytes());
        }
    }
    append_crc(&mut bytes);
    bytes
}
fn byte<R: Read>(r: &mut R, capture: &mut Vec<u8>) -> io::Result<u8> {
    let mut b = [0];
    r.read_exact(&mut b)?;
    capture.push(b[0]);
    Ok(b[0])
}
fn reply<R: Read>(r: &mut R) -> io::Result<Reply> {
    let mut raw = vec![0; 8];
    r.read_exact(&mut raw)?;
    if raw[..3] != [0x4d, 0x43, 2] || raw[7] != 0 || raw[5] > 32 || raw[6] > raw[5] {
        return Err(invalid("reply header"));
    }
    if raw[4] > 3 || (raw[4] == 0 && raw[5] == 0) || (raw[4] != 0 && (raw[5] != 0 || raw[6] != 0)) {
        return Err(invalid("reply status"));
    }
    let mut events = Vec::new();
    for _ in 0..raw[6] {
        let index = byte(r, &mut raw)?;
        let address = byte(r, &mut raw)?;
        let mask = byte(r, &mut raw)?;
        if index >= raw[5]
            || address >= 32
            || mask == 0
            || events.last().map_or(false, |e: &Event| e.index >= index)
        {
            return Err(invalid("event metadata"));
        }
        let mut lanes = Vec::new();
        for lane in 0..8 {
            if mask & (1 << lane) != 0 {
                let mut b = [0; 4];
                r.read_exact(&mut b)?;
                raw.extend(b);
                lanes.push((lane, u32::from_le_bytes(b)));
            }
        }
        events.push(Event {
            index,
            address,
            lanes,
        });
    }
    let mut check = [0; 2];
    r.read_exact(&mut check)?;
    if crc(&raw[2..]) != u16::from_le_bytes(check) {
        return Err(invalid("reply CRC"));
    }
    Ok(Reply {
        seq: raw[3],
        status: raw[4],
        accepted: raw[5],
        events,
        bytes: raw.len() + 2,
    })
}
#[derive(Default)]
struct Model {
    observed: [[u32; 8]; 32],
    known: [bool; 32],
}
impl Model {
    fn apply(&mut self, reset: bool, bypass: bool, mask: u32, items: &[Item]) -> Vec<Event> {
        if reset {
            self.known.fill(false);
        }
        let mut events = Vec::new();
        for (index, item) in items.iter().enumerate() {
            let address = usize::from(item.address);
            let mut lanes = Vec::new();
            for (lane, value) in item.values.iter().copied().enumerate() {
                let previous = self.observed[address][lane];
                if bypass || !self.known[address] || ((previous ^ value) & mask) != 0 {
                    lanes.push((lane as u8, value));
                }
                self.observed[address][lane] = value;
            }
            self.known[address] = true;
            if !lanes.is_empty() {
                events.push(Event {
                    index: index as u8,
                    address: item.address,
                    lanes,
                });
            }
        }
        events
    }
}
#[cfg(windows)]
mod serial {
    use std::ffi::c_void;
    use std::fs::{File, OpenOptions};
    use std::io;
    use std::os::windows::fs::OpenOptionsExt;
    use std::os::windows::io::AsRawHandle;
    #[repr(C)]
    struct Dcb {
        length: u32,
        baud: u32,
        flags: u32,
        reserved: u16,
        xon_limit: u16,
        xoff_limit: u16,
        byte_size: u8,
        parity: u8,
        stop_bits: u8,
        xon: i8,
        xoff: i8,
        error: i8,
        eof: i8,
        event: i8,
        reserved1: u16,
    }
    #[repr(C)]
    struct Timeouts {
        interval: u32,
        read_multiplier: u32,
        read_constant: u32,
        write_multiplier: u32,
        write_constant: u32,
    }
    #[link(name = "kernel32")]
    extern "system" {
        fn GetCommState(handle: *mut c_void, dcb: *mut Dcb) -> i32;
        fn SetCommState(handle: *mut c_void, dcb: *const Dcb) -> i32;
        fn SetCommTimeouts(handle: *mut c_void, timeouts: *const Timeouts) -> i32;
        fn PurgeComm(handle: *mut c_void, flags: u32) -> i32;
        fn SetupComm(handle: *mut c_void, input: u32, output: u32) -> i32;
    }
    fn check(result: i32) -> io::Result<()> {
        if result == 0 {
            Err(io::Error::last_os_error())
        } else {
            Ok(())
        }
    }
    pub fn open(port: &str) -> io::Result<File> {
        if !port.starts_with("COM")
            || !port[3..].chars().all(|c| c.is_ascii_digit())
            || port.len() == 3
        {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "Expected COM port",
            ));
        }
        let f = OpenOptions::new()
            .read(true)
            .write(true)
            .share_mode(0)
            .open(format!("\\\\.\\{port}"))?;
        // SAFETY: the open File owns a valid Win32 handle; the C-compatible structs
        // have documented DCB/COMMTIMEOUTS layout and live through all synchronous calls.
        unsafe {
            let mut dcb: Dcb = std::mem::zeroed();
            dcb.length = std::mem::size_of::<Dcb>() as u32;
            check(GetCommState(f.as_raw_handle(), &mut dcb))?;
            dcb.baud = 115200;
            dcb.flags = 1;
            dcb.byte_size = 8;
            dcb.parity = 0;
            dcb.stop_bits = 0;
            check(SetCommState(f.as_raw_handle(), &dcb))?;
            check(SetupComm(f.as_raw_handle(), 8192, 8192))?;
            check(SetCommTimeouts(
                f.as_raw_handle(),
                &Timeouts {
                    interval: 50,
                    read_multiplier: 0,
                    read_constant: 5000,
                    write_multiplier: 0,
                    write_constant: 5000,
                },
            ))?;
            check(PurgeComm(f.as_raw_handle(), 12))?;
        }
        Ok(f)
    }
}
struct Runner<T> {
    io: T,
    model: Model,
    seq: u8,
    checks: usize,
    values: usize,
    input_bytes: usize,
    output_bytes: usize,
    wall: Duration,
}
impl<T: Read + Write> Runner<T> {
    fn transact(&mut self, packet: &[u8], delay: Duration) -> io::Result<Reply> {
        let start = Instant::now();
        self.io.write_all(packet)?;
        self.io.flush()?;
        if !delay.is_zero() {
            std::thread::sleep(delay);
        }
        let response = reply(&mut self.io)?;
        self.wall += start.elapsed();
        self.input_bytes += packet.len();
        self.output_bytes += response.bytes;
        if response.seq != self.seq {
            return Err(invalid("sequence mismatch"));
        }
        self.seq = self.seq.wrapping_add(1);
        Ok(response)
    }
    fn check(
        &mut self,
        name: &str,
        reset: bool,
        bypass: bool,
        mask: u32,
        items: &[Item],
        delay: Duration,
    ) -> io::Result<Vec<Event>> {
        let expected = self.model.apply(reset, bypass, mask, items);
        let packet = frame(self.seq, reset, bypass, mask, items);
        let actual = self.transact(&packet, delay)?;
        if actual.status != 0
            || actual.accepted as usize != items.len()
            || actual.events != expected
        {
            return Err(invalid(&format!(
                "{name}: actual {actual:?}, expected {expected:?}"
            )));
        }
        self.checks += 1;
        self.values += items.len() * 8;
        Ok(actual.events)
    }
    fn reject(&mut self, name: &str, packet: &[u8], status: u8) -> io::Result<()> {
        let actual = self.transact(packet, Duration::ZERO)?;
        if actual.status != status || actual.accepted != 0 || !actual.events.is_empty() {
            return Err(invalid(&format!("{name}: {actual:?}")));
        }
        self.checks += 1;
        println!("PASS rejection {name} status={status}");
        Ok(())
    }
}
fn random(seed: &mut u32) -> u32 {
    *seed ^= *seed << 13;
    *seed ^= *seed >> 17;
    *seed ^= *seed << 5;
    *seed
}
fn rows() -> Vec<Item> {
    (0..32)
        .map(|address| Item {
            address,
            values: [0; 8],
        })
        .collect()
}
fn digest(previous: u64, address: u8, lane: u8, value: u32) -> u64 {
    previous
        .wrapping_mul(6364136223846793005)
        .wrapping_add(u64::from(value) ^ (u64::from(address) << 8) ^ u64::from(lane))
}
fn baseline(items: &[Item]) -> u64 {
    let mut state = [[0u32; 8]; 32];
    let mut known = [false; 32];
    let mut result = 0;
    for item in items {
        let addr = usize::from(item.address);
        if known[addr] && state[addr] == item.values {
            continue;
        }
        for (lane, value) in item.values.iter().copied().enumerate() {
            if !known[addr] || state[addr][lane] != value {
                result = digest(result, item.address, lane as u8, value);
            }
            state[addr][lane] = value;
        }
        known[addr] = true;
    }
    result
}
fn prepared(events: &[(u8, u8, u32)]) -> u64 {
    events.iter().fold(0, |d, &(a, l, v)| digest(d, a, l, v))
}
fn measure(mut action: impl FnMut() -> u64) -> f64 {
    let mut measurements = Vec::new();
    for _ in 0..5 {
        let start = Instant::now();
        let mut repeats = 0u64;
        while start.elapsed() < Duration::from_millis(50) {
            black_box(action());
            repeats += 1;
        }
        measurements.push(start.elapsed().as_nanos() as f64 / repeats as f64);
    }
    measurements.sort_by(f64::total_cmp);
    measurements[2]
}
fn run<T: Read + Write>(io: T) -> io::Result<()> {
    let mut runner = Runner {
        io,
        model: Model::default(),
        seq: 0,
        checks: 0,
        values: 0,
        input_bytes: 0,
        output_bytes: 0,
        wall: Duration::ZERO,
    };
    let zero = rows();
    runner.check(
        "initial zero state",
        true,
        false,
        u32::MAX,
        &zero,
        Duration::ZERO,
    )?;
    runner.check("unchanged", false, false, u32::MAX, &zero, Duration::ZERO)?;
    let transitions = vec![
        Item {
            address: 7,
            values: [1; 8],
        },
        Item {
            address: 7,
            values: [0; 8],
        },
        Item {
            address: 7,
            values: [0; 8],
        },
    ];
    runner.check(
        "change and return",
        false,
        false,
        u32::MAX,
        &transitions,
        Duration::ZERO,
    )?;
    let mut lane_cases = Vec::new();
    for lane in 0..8 {
        let mut item = Item {
            address: lane,
            values: [0; 8],
        };
        item.values[lane as usize] = 1u32 << 31;
        lane_cases.push(item);
    }
    runner.check(
        "independent lanes high bit",
        false,
        false,
        u32::MAX,
        &lane_cases,
        Duration::ZERO,
    )?;
    runner.check(
        "repeat lane state",
        false,
        false,
        u32::MAX,
        &lane_cases,
        Duration::ZERO,
    )?;
    let masked = vec![
        Item {
            address: 31,
            values: [0x100; 8],
        },
        Item {
            address: 31,
            values: [0x200; 8],
        },
    ];
    runner.check(
        "masked previous-observation updates",
        true,
        false,
        0xff,
        &masked,
        Duration::ZERO,
    )?;
    runner.check(
        "mask reconfigure observes latest",
        false,
        false,
        u32::MAX,
        &masked[1..],
        Duration::ZERO,
    )?;
    runner.check(
        "zero mask initial state",
        true,
        false,
        0,
        &zero,
        Duration::ZERO,
    )?;
    runner.check(
        "zero mask repeated",
        false,
        false,
        0,
        &lane_cases,
        Duration::ZERO,
    )?;
    runner.check("bypass repeated", false, true, 0, &zero, Duration::ZERO)?;
    let extremes: Vec<_> = (0..32)
        .map(|address| Item {
            address,
            values: if address % 2 == 0 {
                [u32::MAX; 8]
            } else {
                [0x80000000; 8]
            },
        })
        .collect();
    runner.check(
        "all addresses extremes burst",
        true,
        false,
        u32::MAX,
        &extremes,
        Duration::from_millis(100),
    )?;
    println!(
        "PASS directed values, addresses, lane masks, reset, configuration, delayed host read"
    );
    let sentinel: Vec<_> = (0..32)
        .map(|address| Item {
            address,
            values: [0x12345678u32.wrapping_add(u32::from(address)); 8],
        })
        .collect();
    runner.check("sentinel", true, false, u32::MAX, &sentinel, Duration::ZERO)?;
    let mut corrupt = frame(runner.seq, true, false, u32::MAX, &zero);
    let last = corrupt.len() - 1;
    corrupt[last] ^= 1;
    runner.reject("CRC does not commit reset", &corrupt, 1)?;
    runner.check(
        "CRC preserved state",
        false,
        false,
        u32::MAX,
        &sentinel,
        Duration::ZERO,
    )?;
    let bad_address = vec![Item {
        address: 32,
        values: [u32::MAX; 8],
    }];
    let packet = frame(runner.seq, true, false, u32::MAX, &bad_address);
    runner.reject("invalid address does not commit", &packet, 2)?;
    runner.check(
        "address preserved state",
        false,
        false,
        u32::MAX,
        &sentinel,
        Duration::ZERO,
    )?;
    let mut bad = frame(runner.seq, true, false, u32::MAX, &zero);
    bad[2] = 99;
    bad.truncate(bad.len() - 2);
    append_crc(&mut bad);
    runner.reject("unknown version", &bad, 2)?;
    let mut bad = frame(runner.seq, true, false, u32::MAX, &zero);
    bad[5] |= 0x80;
    bad.truncate(bad.len() - 2);
    append_crc(&mut bad);
    runner.reject("unknown flags", &bad, 2)?;
    let mut bad = frame(runner.seq, true, false, u32::MAX, &zero);
    bad[10] = 33;
    bad.truncate(11);
    runner.reject("oversize count", &bad, 2)?;
    let mut bad = frame(runner.seq, true, false, u32::MAX, &zero);
    bad.truncate(20);
    runner.reject("truncated payload timeout", &bad, 3)?;
    runner.check(
        "all rejects preserved state",
        false,
        false,
        u32::MAX,
        &sentinel,
        Duration::ZERO,
    )?;
    let mut noise = vec![0, 0xff, 0xa5];
    noise.extend(frame(runner.seq, false, false, u32::MAX, &sentinel));
    let actual = runner.transact(&noise, Duration::ZERO)?;
    if actual.status != 0 || !actual.events.is_empty() {
        return Err(invalid("resynchronization"));
    }
    runner.checks += 1;
    println!("PASS stream resynchronization after malformed requests");
    let mut seed = 0x729a1234u32;
    let mut observed = [[0u32; 8]; 32];
    for batch in 0..128 {
        let mask = match batch % 4 {
            0 => u32::MAX,
            1 => 0xff,
            2 => 0x80000000,
            _ => 0,
        };
        let mut items = Vec::new();
        for _ in 0..32 {
            let address = (random(&mut seed) % 32) as u8;
            let mut values = observed[address as usize];
            for value in &mut values {
                if random(&mut seed) % 8 == 0 {
                    *value = random(&mut seed);
                }
            }
            observed[address as usize] = values;
            items.push(Item { address, values });
        }
        runner.check(
            "seeded random batch",
            batch % 17 == 0,
            batch % 11 == 0,
            mask,
            &items,
            Duration::ZERO,
        )?;
    }
    println!("PASS 4096 random updates with resets, masks, bypass and sequence wrap");
    let mut sparse = Vec::new();
    let mut values = [[0u32; 8]; 32];
    for index in 0..8192 {
        let address = (index % 32) as u8;
        if index % 1024 == 0 {
            let lane = (index / 1024) % 8;
            values[address as usize][lane] ^= 1;
        }
        sparse.push(Item {
            address,
            values: values[address as usize],
        });
    }
    let input_before = runner.input_bytes;
    let output_before = runner.output_bytes;
    let time_before = runner.wall;
    let mut actual_events = Vec::new();
    for (index, items) in sparse.chunks(32).enumerate() {
        let events = runner.check(
            "sparse payload",
            index == 0,
            false,
            u32::MAX,
            items,
            Duration::ZERO,
        )?;
        for event in events {
            for (lane, value) in event.lanes {
                actual_events.push((event.address, lane, value));
            }
        }
    }
    let baseline_digest = baseline(&sparse);
    if baseline_digest != prepared(&actual_events) {
        return Err(invalid("consumer digest mismatch"));
    }
    let baseline_ns = measure(|| baseline(black_box(&sparse)));
    let prepared_ns = measure(|| prepared(black_box(&actual_events)));
    println!("PASS sparse application payload and independent CPU consumer digest");
    println!("{{\"hardware_requests_checked\":{},\"lane_values_checked\":{},\"total_request_bytes\":{},\"total_response_bytes\":{},\"serial_transaction_seconds\":{:.6},\"sparse_input_values\":{},\"sparse_output_values\":{},\"sparse_request_bytes\":{},\"sparse_response_bytes\":{},\"sparse_serial_seconds\":{:.6},\"cpu_reference_median_ns\":{:.2},\"cpu_prepared_median_ns\":{:.2},\"cpu_reference_over_prepared\":{:.3}}}",runner.checks,runner.values,runner.input_bytes,runner.output_bytes,runner.wall.as_secs_f64(),sparse.len()*8,actual_events.len(),runner.input_bytes-input_before,runner.output_bytes-output_before,(runner.wall-time_before).as_secs_f64(),baseline_ns,prepared_ns,baseline_ns/prepared_ns);
    println!("LIMIT: synthetic host-only microbenchmark; UART round trips are included separately. No whole-system speedup or energy measurement.");
    Ok(())
}
fn main() -> io::Result<()> {
    let args: Vec<_> = std::env::args().collect();
    if args.iter().any(|a| a == "--onchip-manifest") {
        return onchip::manifest(args.get(3).map_or("onchip-cases.jsonl", String::as_str));
    }
    if args.iter().any(|a| a == "--onchip-fixtures") {
        return onchip::fixtures(args.get(3).map_or("onchip-fixtures.txt", String::as_str));
    }
    #[cfg(windows)]
    {
        let port = args.get(1).map_or("COM5", String::as_str);
        if args.iter().any(|a| a == "--onchip-clean") {
            onchip::clean(serial::open(port)?)
        } else if args.iter().any(|a| a == "--onchip") {
            onchip::run(serial::open(port)?)
        } else if args.iter().any(|a| a == "--bench-grid") {
            audit::bench_grid(serial::open(port)?)
        } else if args.iter().any(|a| a == "--audit") {
            audit::run(serial::open(port)?)
        } else {
            run(serial::open(port)?)
        }
    }
    #[cfg(not(windows))]
    {
        let _ = args;
        Err(io::Error::new(
            io::ErrorKind::Unsupported,
            "Windows COM diagnostic; model/protocol unit tests are portable",
        ))
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn known_crc() {
        assert_eq!(crc(b"123456789"), 0x29b1);
    }
    #[test]
    fn model_updates_masked_observations() {
        let mut model = Model::default();
        let a = Item {
            address: 0,
            values: [0x100; 8],
        };
        let b = Item {
            address: 0,
            values: [0x200; 8],
        };
        assert_eq!(model.apply(true, false, 0xff, &[a]).len(), 1);
        assert!(model.apply(false, false, 0xff, &[b.clone()]).is_empty());
        assert!(model.apply(false, false, u32::MAX, &[b]).is_empty());
    }
    #[test]
    fn return_transition_preserved() {
        let mut m = Model::default();
        let items = vec![
            Item {
                address: 0,
                values: [0; 8],
            },
            Item {
                address: 0,
                values: [1; 8],
            },
            Item {
                address: 0,
                values: [0; 8],
            },
        ];
        assert_eq!(m.apply(false, false, u32::MAX, &items).len(), 3);
    }
    #[test]
    fn reply_parser_and_corruption() {
        let mut p = vec![0x4d, 0x43, 2, 7, 0, 1, 1, 0, 0, 5, 0x80];
        p.extend(0x12345678u32.to_le_bytes());
        append_crc(&mut p);
        let parsed = reply(&mut &p[..]).unwrap();
        assert_eq!(parsed.events[0].lanes, vec![(7, 0x12345678)]);
        p[12] ^= 1;
        assert!(reply(&mut &p[..]).is_err());
    }
    #[test]
    fn bounded_decoder() {
        let mut p = vec![0x4d, 0x43, 2, 7, 0, 33, 0, 0];
        append_crc(&mut p);
        assert!(reply(&mut &p[..]).is_err());
    }
}
