mod bench;
#[cfg(windows)]
mod interactive;
mod model;
mod protocol;
#[cfg(windows)]
mod serial;
use model::Model;
use protocol::{Command, Reply};
use std::{
    env,
    fs::{self, File},
    io::{BufWriter, Read, Write},
    time::Instant,
};
struct Runner {
    model: Model,
    seq: u8,
    fixture: Option<File>,
    io: Option<File>,
    commands: usize,
    runs: usize,
    fanout: u8,
    raw: Option<BufWriter<File>>,
}
impl Runner {
    fn new(fixture: Option<File>, io: Option<File>) -> Self {
        Self {
            model: Model::default(),
            seq: 0,
            fixture,
            io,
            commands: 0,
            runs: 0,
            fanout: 0,
            raw: if env::args().nth(1).as_deref() == Some("--hardware") {
                Some(BufWriter::new(
                    File::create(env::args().nth(3).expect("raw JSONL output path")).unwrap(),
                ))
            } else {
                None
            },
        }
    }
    fn step(&mut self, mut c: Command) {
        c.seq = self.seq;
        self.seq = self.seq.wrapping_add(1);
        let status = self.model.execute(&c);
        let expected = self.model.reply(&c, status);
        expected.validate();
        let packet = c.packet();
        if let Some(f) = &mut self.fixture {
            let mut mask = [255u8; 638];
            mask[608..616].fill(0);
            for v in packet.iter().rev() {
                write!(f, "{v:02x}").unwrap();
            }
            write!(f, " ").unwrap();
            for v in expected.0[..638].iter().rev() {
                write!(f, "{v:02x}").unwrap();
            }
            write!(f, " ").unwrap();
            for v in mask.iter().rev() {
                write!(f, "{v:02x}").unwrap();
            }
            writeln!(f).unwrap();
        }
        if let Some(f) = &mut self.io {
            let now = Instant::now();
            f.write_all(&packet).expect("command write");
            let mut b = [0u8; 640];
            f.read_exact(&mut b).expect("reply read");
            let actual = Reply(b);

            let wall = now.elapsed().as_secs_f64();
            if let Some(raw) = &mut self.raw {
                write!(
                    raw,
                    "{{\"fanout\":{},\"serial_seconds\":{wall:.6},\"request\":\"",
                    self.fanout
                )
                .unwrap();
                for b in packet {
                    write!(raw, "{b:02x}").unwrap();
                }
                write!(raw, "\",\"response\":\"").unwrap();
                for b in actual.0 {
                    write!(raw, "{b:02x}").unwrap();
                }
                writeln!(raw, "\"}}").unwrap();
            }
            if let Some(raw) = &mut self.raw {
                raw.flush().unwrap();
            }
            actual.compare(&expected);
            if c.op == 8 && status == 0 {
                self.runs += 1;
                println!("{{\"run\":{},\"fanout\":{},\"mode\":{},\"frames\":{},\"updates\":{},\"shift\":{},\"pattern\":{},\"seed\":{},\"cycles\":{},\"verify_cycles\":{},\"accepted\":{},\"changed\":{},\"region_ops\":{},\"emitted\":{},\"errors\":{},\"trace\":{},\"wall_seconds\":{:.6}}}",self.runs,self.fanout,self.model.mode,self.model.frames,self.model.updates,self.model.shift,self.model.pattern,self.model.seed,self.model.cycles,self.model.verify,self.model.accepted,self.model.changed,self.model.ops,self.model.emitted,self.model.errors,self.model.trace,wall);
            }
        }
        self.commands += 1;
        if c.op == 8 && status == 0 && self.io.is_some() {
            self.step(Command::new(0));
        }
    }
    fn raw_trial(&mut self, bytes: &[u8], echo: Command, status: u8) {
        let expected = self.model.reply(&echo, status);
        let f = self.io.as_mut().expect("hardware audit");
        let t = Instant::now();
        f.write_all(bytes).unwrap();
        let mut data = [0; 640];
        f.read_exact(&mut data).unwrap();
        let reply = Reply(data);

        let wall = t.elapsed().as_secs_f64();
        if let Some(raw) = &mut self.raw {
            write!(
                raw,
                "{{\"fanout\":{},\"serial_seconds\":{wall:.6},\"request\":\"",
                self.fanout
            )
            .unwrap();
            for b in bytes {
                write!(raw, "{b:02x}").unwrap();
            }
            write!(raw, "\",\"response\":\"").unwrap();
            for b in reply.0 {
                write!(raw, "{b:02x}").unwrap();
            }
            writeln!(raw, "\"}}").unwrap();
        }
        if let Some(raw) = &mut self.raw {
            raw.flush().unwrap();
        }
        reply.compare(&expected);
        self.commands += 1;
    }
    fn memory_audit(&mut self) {
        self.step(Command::run(2, 1, 0, 0, 2, 0));
        self.step(Command::run(3, 1, 0, 0, 2, 0));
        self.step(Command::run(0, 2, 65535, 0, 1, 0x80000000));
        self.step(Command::run(2, 1, 0, 0, 0, 0x4d435055));
        let mut addresses = vec![0u16, 15, 16, 255, 256, 4095, 4096, 32767, 32768, 65535];
        for bit in 0..16 {
            addresses.push(1u16 << bit);
            addresses.push(!(1u16 << bit));
        }
        let mut random = 1729u32;
        for _ in 0..64 {
            random = random.wrapping_mul(1664525).wrapping_add(1013904223);
            addresses.push(random as u16);
        }
        addresses.sort_unstable();
        addresses.dedup();
        for &a in &addresses {
            let mut c = Command::new(9);
            c.args[..2].copy_from_slice(&a.to_le_bytes());
            self.step(c);
        }
        self.step(Command::new(5));
        for bit in 0..16 {
            self.step(Command::write(1u16 << bit, 1u16 << bit));
            self.step(Command::write(!(1u16 << bit), !(1u16 << bit)));
        }
        self.step(Command::new(7));
        for bit in 0..16 {
            for a in [1u16 << bit, !(1u16 << bit)] {
                let mut c = Command::new(9);
                c.args[..2].copy_from_slice(&a.to_le_bytes());
                self.step(c);
            }
        }
        println!("MEMORY_AUDIT_PASS bijective_full_grid_pattern=true read_addresses={} walking_bit_writes=32",addresses.len());
    }
    fn protocol_audit(&mut self) {
        self.step(Command::new(5));
        self.step(Command::tile(0, 0));
        self.step(Command::rule(0, 0, 0));
        self.step(Command::new(4));
        for position in 2..24 {
            for bit in 0..8 {
                let mut c = Command::new(1);
                c.seq = self.seq;
                self.seq = self.seq.wrapping_add(1);
                let mut bytes = c.packet();
                bytes[position] ^= 1 << bit;
                c.op = bytes[3];
                c.seq = bytes[4];
                self.raw_trial(&bytes, c, 1);
            }
        }
        for length in 2..24 {
            let mut c = Command::new(1);
            c.seq = self.seq;
            self.seq = self.seq.wrapping_add(1);
            let bytes = c.packet();
            if length < 4 {
                c.op = 0;
            }
            if length < 5 {
                c.seq = 0;
            }
            self.raw_trial(&bytes[..length], c, 4);
        }
        for version in [0, 3, 5, 255] {
            let mut c = Command::new(1);
            c.seq = self.seq;
            self.seq = self.seq.wrapping_add(1);
            let mut bytes = c.packet();
            bytes[2] = version;
            let crc = protocol::crc(&bytes[2..22]);
            bytes[22..24].copy_from_slice(&crc.to_le_bytes());
            self.raw_trial(&bytes, c, 2);
        }
        self.io
            .as_mut()
            .unwrap()
            .write_all(&[0x10, 0x20, 0xa5, 0x11])
            .unwrap();
        self.step(Command::new(0));
        self.step(Command::new(7));
        self.step(Command::new(4)); // Detect any forbidden writes that leaked into shadow configuration.
        self.step(Command::new(0));
        println!("PROTOCOL_AUDIT_PASS request_bit_flips=176 truncated_prefixes=22 wrong_versions=4 resynchronization=true");
    }
    fn quick(&mut self) {
        self.step(Command::new(1));
        self.step(Command::new(0));
        for (t, mask) in [(0, 1), (15, 0x8001), (240, 0x8000), (255, 0xffff)] {
            self.step(Command::tile(t, mask));
        }
        for r in 0..16 {
            self.step(Command::rule(r, 3, 196605));
        }
        self.step(Command::new(4));
        self.step(Command::new(5));
        for (a, v) in [
            (0, 65535),
            (1, 65535),
            (0, 0),
            (2, 17),
            (65535, 65535),
            (65534, 65535),
            (65533, 65535),
        ] {
            self.step(Command::write(a, v));
        }
        self.step(Command::new(4)); // illegal while epoch is open: must not commit
        self.step(Command::new(7));
        for a in [0u16, 1, 2, 16, 255, 256, 65535] {
            let mut c = Command::new(9);
            c.args[..2].copy_from_slice(&a.to_le_bytes());
            self.step(c);
        }
        self.step(Command::new(5));
        self.step(Command::write(65535, 0));
        self.step(Command::write(65534, 0));
        self.step(Command::write(65533, 0));
        self.step(Command::new(7));
        self.step(Command::tile(0, 2));
        self.step(Command::rule(0, 2, 0));
        self.step(Command::rule(1, 1, u64::MAX));
        self.step(Command::new(4));
        self.step(Command::new(5));
        self.step(Command::write(1, 17));
        self.step(Command::write(0, 16));
        self.step(Command::new(7));
        for mut c in [
            Command::new(255),
            Command::rule(16, 0, 0),
            Command::rule(0, 4, 0),
            Command::run(0, 0, 1, 0, 1, 0),
            Command::run(0, 1, 1, 17, 1, 0),
            Command::run(0, 1, 1, 0, 5, 0),
            Command::run(8, 1, 1, 0, 1, 0),
        ] {
            c.seq = 0;
            self.step(c);
        }
        let mut c = Command::new(0);
        c.args[15] = 1;
        self.step(c);
        self.step(Command::write(0, 10)); // illegal outside epoch
        for mode in [0u8, 1, 2, 3] {
            self.step(Command::run(mode, 2, 8, 16, 1, 1729));
        }
        for mode in [0u8, 1] {
            self.step(Command::run(mode, 2, 4, 0, 4, 65535));
        }
        self.step(Command::run(4, 1, 4, 0, 1, 0));
        self.step(Command::run(0, 1, 4, 0, 1, 0));
        self.step(Command::new(0));
    }
    fn bound_fixtures(&mut self) {
        for t in 0..256 {
            self.step(Command::tile(t as u8, u16::MAX));
        }
        self.step(Command::new(4));
        self.step(Command::run(2, 1, 0, 0, 2, 0));
        self.step(Command::run(3, 1, 0, 0, 2, 0));
        self.step(Command::run(2, 2, 0, 0, 2, 0));
        self.step(Command::run(3, 2, 0, 0, 2, 0));
        self.step(Command::run(0, 2, 65535, 0, 1, 0x80000000));
        self.step(Command::run(1, 2, 65535, 0, 1, 0x80000000));
    }
    fn configure(&mut self, fanout: u8) {
        self.fanout = fanout;
        self.step(Command::new(1));
        for t in 0..256 {
            self.step(Command::tile(t as u8, membership(t, fanout)));
        }
        for r in 0..16 {
            self.step(Command::rule(r, 3, (r as u64 + 1) * 200000));
        }
        self.step(Command::new(4));
    }
    fn matrix(&mut self) {
        self.quick();
        for fanout in [1, 4, 16] {
            self.configure(fanout);
            for repeat in 0..2 {
                for (flags, frames, updates, shift, pattern) in cases() {
                    for order in 0..2 {
                        let full = if repeat == 0 { order } else { 1 - order };
                        self.step(Command::run(
                            flags | full,
                            frames,
                            updates,
                            shift,
                            pattern,
                            0x1234,
                        ));
                    }
                }
            }
        }
        if self.io.is_some() {
            self.memory_audit();
            self.protocol_audit();
            println!(
                "ALL_PHYSICAL_GRID_CHECKS_PASS commands={} benchmark_runs={}",
                self.commands, self.runs
            );
        } else {
            println!("REFERENCE_GRID_CHECKS_PASS commands={}", self.commands);
        }
    }
}
pub fn membership(t: usize, fanout: u8) -> u16 {
    match fanout {
        1 => 1u16 << (t % 16),
        4 => 0x000fu16.rotate_left((t % 16) as u32),
        16 => u16::MAX,
        _ => panic!("fanout"),
    }
}
pub fn cases() -> [(u8, u16, u16, u8, u8); 8] {
    [
        (0, 8, 16, 0, 1),
        (0, 8, 1024, 0, 1),
        (2, 8, 0, 10, 1),
        (2, 4, 0, 0, 1),
        (2, 4, 0, 0, 0),
        (2, 4, 0, 0, 3),
        (0, 4, 32, 0, 4),
        (2, 4, 0, 0, 2),
    ]
}
fn main() {
    let args: Vec<_> = env::args().collect();
    #[cfg(windows)]
    if interactive::run(&args) {
        return;
    }
    match args.get(1).map(String::as_str) {
        Some("--fixtures") => {
            let mut r = Runner::new(
                Some(File::create(args.get(2).expect("fixture path")).unwrap()),
                None,
            );
            r.quick();
            r.bound_fixtures();
            println!("FIXTURES_PASS commands={}", r.commands);
        }
        Some("--reference") => Runner::new(None, None).matrix(),
        Some("--bench") => bench::run(args.get(2).expect("JSONL output")),
        #[cfg(windows)]
        Some("--hardware") => {
            let f = serial::open(args.get(2).expect("COM port")).unwrap();
            Runner::new(None, Some(f)).matrix();
        }
        _ => {
            let _ = fs::metadata(".");
            panic!("usage: --fixtures FILE | --reference | --bench FILE | --hardware COM5");
        }
    }
}
