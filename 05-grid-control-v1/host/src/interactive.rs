use crate::protocol::{Command, Reply};
use std::io::{Read, Write};
fn number(s: &str) -> u64 {
    if let Some(v) = s.strip_prefix("0x") {
        u64::from_str_radix(v, 16).expect("hex integer")
    } else {
        s.parse().expect("unsigned integer")
    }
}
fn u16arg(args: &[String], n: usize) -> u16 {
    u16::try_from(number(args.get(n).expect("missing argument"))).expect("16-bit argument")
}
pub fn run(args: &[String]) -> bool {
    let op = args.get(1).map(String::as_str).unwrap_or("");
    if ![
        "--query", "--read", "--set", "--region", "--tile", "--reset", "--begin", "--write",
        "--end",
    ]
    .contains(&op)
    {
        return false;
    }
    let mut port = crate::serial::open(args.get(2).expect("COM port")).expect("open serial");
    let mut seq = 0u8;
    let mut send = |mut c: Command| {
        c.seq = seq;
        seq = seq.wrapping_add(1);
        port.write_all(&c.packet()).unwrap();
        let mut data = [0; 640];
        port.read_exact(&mut data).unwrap();
        let r = Reply(data);
        r.validate();
        assert_eq!(r.0[4], c.seq);
        assert_eq!(r.0[5], c.op);
        assert_eq!(r.0[6], 0, "device rejected operation");
        r
    };
    let result = match op {
        "--query" => send(Command::new(0)),
        "--begin" => send(Command::new(5)),
        "--end" => send(Command::new(7)),
        "--write" => send(Command::write(u16arg(args, 3), u16arg(args, 4))),
        "--reset" => send(Command::new(1)),
        "--read" => {
            let mut c = Command::new(9);
            c.args[..2].copy_from_slice(&u16arg(args, 3).to_le_bytes());
            send(c)
        }
        "--set" => {
            let a = u16arg(args, 3);
            let v = u16arg(args, 4);
            send(Command::new(5));
            send(Command::write(a, v));
            send(Command::new(7))
        }
        "--region" => {
            let r = u8::try_from(number(args.get(3).expect("region"))).unwrap();
            let mode = u8::try_from(number(args.get(4).expect("report mode"))).unwrap();
            let threshold = number(args.get(5).expect("threshold"));
            assert!(r < 16 && mode < 4);
            send(Command::rule(r, mode, threshold));
            send(Command::new(4))
        }
        "--tile" => {
            let tile = u8::try_from(number(args.get(3).expect("tile"))).unwrap();
            let mask = u16arg(args, 4);
            send(Command::tile(tile, mask));
            send(Command::new(4))
        }
        _ => unreachable!(),
    };
    let b = &result.0;
    let get16 = |p: usize| u16::from_le_bytes(b[p..p + 2].try_into().unwrap());
    let get32 = |p: usize| u32::from_le_bytes(b[p..p + 4].try_into().unwrap());
    let get64 = |p: usize| u64::from_le_bytes(b[p..p + 8].try_into().unwrap());
    println!(
        "epoch={} generation={} events={:04x} rising={:04x} falling={:04x} errors={} read[{}]={}",
        get32(8),
        get32(12),
        get16(72),
        get16(74),
        get16(76),
        get16(78),
        get16(82),
        get16(80)
    );
    for r in 0..16 {
        let p = 96 + r * 32;
        println!(
            "region={r} sum={} squares={} nonzero={} cells={} threshold={}",
            get64(p),
            get64(p + 8),
            get32(p + 16),
            get32(p + 20),
            get64(p + 24)
        );
    }
    true
}
