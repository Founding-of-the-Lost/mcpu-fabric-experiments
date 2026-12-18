use super::*;
#[derive(Clone, Copy, Debug)]
struct Config {
    mode: u8,
    log: u8,
    shift: u8,
    rounds: u8,
    seed: u32,
}
#[derive(Clone, Debug, PartialEq, Eq)]
struct Expected {
    cycles: u64,
    batches: u64,
    inspected: u64,
    jobs: u64,
    event_batches: u64,
    event_words: u64,
    checksum: u32,
    errors: u16,
    first_actual: u32,
    first_expected: u32,
    first_cell: u8,
}
fn value(index: u32, lane: u32, c: Config) -> u32 {
    let address = index & 31;
    let epoch = ((index >> 5) + lane * 13 + address * 7) >> c.shift;
    epoch ^ c.seed ^ 0x9e3779b9u32.wrapping_mul(lane + 1) ^ (address * 0x01010101)
}
fn transformed(v: u32, cell: u32, rounds: u8) -> u32 {
    let mut h = v ^ cell ^ 0xd1b54a35;
    for _ in 0..rounds {
        h = h.rotate_left(5).wrapping_add(h ^ 0xa5a5a5a5);
    }
    h
}
#[cfg(test)]
fn dirty(index: u32, c: Config) -> u8 {
    if index < 32 {
        return 0xff;
    }
    let address = index & 31;
    let visit = index >> 5;
    let mut mask = 0;
    for lane in 0..8 {
        let off = lane * 13 + address * 7;
        if ((visit + off) >> c.shift) != ((visit - 1 + off) >> c.shift) {
            mask |= 1 << lane;
        }
    }
    mask
}
fn expected(c: Config) -> Expected {
    let n = 1u64 << c.log;
    let last_visit = n / 32 - 1;
    let step = 1u64 << c.shift;
    let mut jobs = 0;
    let mut transitions = Vec::new();
    for cell in 0..256u64 {
        let address = cell & 31;
        let lane = cell >> 5;
        let offset = lane * 13 + address * 7;
        jobs += 1 + (last_visit + offset) / step - offset / step;
        if c.mode & 1 == 0 && c.shift >= 4 {
            let mut visit = step - offset % step;
            while visit <= last_visit {
                transitions.push(visit * 32 + address);
                visit += step;
            }
        }
    }
    let (cycles, event_batches) = if c.mode & 1 != 0 {
        (2 + 18 * n + u64::from(c.rounds) * jobs, n)
    } else if c.shift < 4 {
        (2 + (2 + u64::from(c.rounds)) * jobs + 2 * n, n)
    } else {
        let mut events: Vec<(u64, u64)> = (0..32).map(|index| (index, 8)).collect();
        transitions.sort_unstable();
        for index in transitions {
            if let Some(last) = events.last_mut() {
                if last.0 == index {
                    last.1 += 1;
                    continue;
                }
            }
            events.push((index, 1));
        }
        let mut consumed = 2;
        let mut previous_index = 0;
        let mut previous_service = (2 + u64::from(c.rounds)) * events[0].1 + 2;
        for &(index, words) in &events[1..] {
            consumed += (index - previous_index).max(previous_service);
            previous_index = index;
            previous_service = (2 + u64::from(c.rounds)) * words + 2;
        }
        (
            consumed + (n - 1 - previous_index).max(previous_service),
            events.len() as u64,
        )
    };
    let mut checksum = 0u32;
    let mut first_expected = 0;
    for cell in 0..256u32 {
        let address = cell & 31;
        let lane = cell >> 5;
        let golden = transformed(value(n as u32 - 32 + address, lane, c), cell, c.rounds);
        if cell == 0 {
            first_expected = golden;
        }
        let actual = golden ^ u32::from(c.mode & 2 != 0 && cell == 0);
        checksum = checksum.rotate_left(1) ^ actual ^ cell;
    }
    let injected = c.mode & 2 != 0;
    Expected {
        cycles,
        batches: n,
        inspected: if c.mode & 1 != 0 { n * 8 } else { jobs },
        jobs,
        event_batches,
        event_words: if c.mode & 1 != 0 { n * 8 } else { jobs },
        checksum,
        errors: u16::from(injected),
        first_actual: if injected { first_expected ^ 1 } else { 0 },
        first_expected: if injected { first_expected } else { 0 },
        first_cell: 0,
    }
}
#[cfg(test)]
fn literal_cycles(c: Config) -> u64 {
    let n = 1u32 << c.log;
    let mut source = 0;
    let mut pending: Option<u8> = None;
    let mut remaining = 0u64;
    let mut cycles = 0;
    loop {
        cycles += 1;
        if source == n && pending.is_none() && remaining == 0 {
            return cycles;
        }
        let ready = pending.is_none() || remaining == 0;
        if remaining == 0 {
            if let Some(bits) = pending {
                let relevant = dirty(source.saturating_sub(1), c).count_ones();
                let selected = bits.count_ones();
                remaining = 2 * u64::from(selected) + u64::from(c.rounds) * u64::from(relevant) + 1;
            }
        } else {
            remaining -= 1;
        }
        if ready {
            if source < n {
                let relevant = dirty(source, c);
                pending = if c.mode & 1 != 0 {
                    Some(0xff)
                } else if relevant != 0 {
                    Some(relevant)
                } else {
                    None
                };
                source += 1;
            } else {
                pending = None;
            }
        }
    }
}
fn request(seq: u8, opcode: u8, c: Config) -> Vec<u8> {
    let mut p = vec![0xa5, 0x5a, 3, opcode, seq, c.mode, c.log, c.shift, c.rounds];
    p.extend(c.seed.to_le_bytes());
    append_crc(&mut p);
    p
}
#[derive(Debug)]
struct Summary {
    seq: u8,
    status: u8,
    config: Config,
    result: Expected,
}
fn decode<R: Read>(io: &mut R) -> io::Result<Summary> {
    let mut p = [0u8; 80];
    io.read_exact(&mut p)?;
    if p[..3] != [0x4d, 0x43, 3]
        || p[9] != 0
        || p[77] != 0
        || crc(&p[2..78]) != u16::from_le_bytes([p[78], p[79]])
    {
        return Err(invalid("on-chip summary framing/CRC"));
    }
    let word = |offset: usize| u32::from_le_bytes(p[offset..offset + 4].try_into().unwrap());
    let wide = |offset: usize| u64::from_le_bytes(p[offset..offset + 8].try_into().unwrap());
    Ok(Summary {
        seq: p[3],
        status: p[4],
        config: Config {
            mode: p[5],
            log: p[6],
            shift: p[7],
            rounds: p[8],
            seed: word(10),
        },
        result: Expected {
            cycles: wide(14),
            batches: wide(22),
            inspected: wide(30),
            jobs: wide(38),
            event_batches: wide(46),
            event_words: wide(54),
            checksum: word(62),
            errors: u16::from_le_bytes([p[66], p[67]]),
            first_actual: word(68),
            first_expected: word(72),
            first_cell: p[76],
        },
    })
}
fn check(summary: &Summary, seq: u8, c: Config, e: &Expected) -> io::Result<()> {
    if summary.seq != seq
        || summary.status != 0
        || summary.config.mode != c.mode
        || summary.config.log != c.log
        || summary.config.shift != c.shift
        || summary.config.rounds != c.rounds
        || summary.config.seed != c.seed
        || summary.result != *e
    {
        return Err(invalid(&format!(
            "on-chip mismatch: actual {summary:?}; expected {c:?} {e:?}"
        )));
    }
    Ok(())
}
fn cases() -> Vec<Config> {
    let mut cases = Vec::new();
    for (log, shift, rounds) in [
        (5, 0, 1),
        (8, 4, 1),
        (12, 24, 8),
        (20, 0, 1),
        (20, 1, 1),
        (20, 4, 1),
        (20, 10, 1),
        (20, 24, 1),
        (20, 0, 8),
        (20, 1, 8),
        (20, 4, 8),
        (20, 10, 8),
        (20, 24, 8),
        (24, 10, 8),
        (24, 24, 8),
        (22, 0, 8),
        (16, 0, 16),
        (20, 10, 16),
    ] {
        for mode in [1, 0] {
            cases.push(Config {
                mode,
                log,
                shift,
                rounds,
                seed: 0x1234abcd,
            });
        }
    }
    for seed in [0x9e3779b9, 0xffffffff] {
        for mode in [1, 0] {
            cases.push(Config {
                mode,
                log: 16,
                shift: 4,
                rounds: 8,
                seed,
            });
        }
    }
    for mode in [2, 3] {
        cases.push(Config {
            mode,
            log: 12,
            shift: 4,
            rounds: 8,
            seed: 0x87654321,
        });
    }
    cases
}
pub(super) fn fixtures(path: &str) -> io::Result<()> {
    let mut file = std::fs::File::create(path)?;
    for (log, shift, rounds, mode) in [
        (5, 0, 1, 1),
        (5, 0, 1, 0),
        (7, 4, 2, 1),
        (7, 4, 2, 0),
        (10, 10, 8, 1),
        (10, 10, 8, 0),
        (8, 24, 4, 0),
        (8, 1, 3, 0),
        (8, 0, 2, 2),
        (6, 24, 16, 0),
        (6, 24, 16, 1),
    ] {
        let c = Config {
            mode,
            log,
            shift,
            rounds,
            seed: 0x1234abcd,
        };
        let e = expected(c);
        writeln!(
            file,
            "{} {} {} {} {:08x} {} {} {} {} {} {} {:08x} {} {:08x} {:08x}",
            mode,
            log,
            shift,
            rounds,
            c.seed,
            e.cycles,
            e.batches,
            e.inspected,
            e.jobs,
            e.event_batches,
            e.event_words,
            e.checksum,
            e.errors,
            e.first_actual,
            e.first_expected
        )?;
    }
    Ok(())
}
pub(super) fn manifest(path: &str) -> io::Result<()> {
    let mut file = std::fs::File::create(path)?;
    for c in cases() {
        let e = expected(c);
        writeln!(file,"{{\"mode\":{},\"log_batches\":{},\"change_shift\":{},\"kernel_rounds\":{},\"seed\":{},\"expected_cycles\":{},\"expected_jobs\":{},\"expected_checksum\":{},\"expected_errors\":{}}}",c.mode,c.log,c.shift,c.rounds,c.seed,e.cycles,e.jobs,e.checksum,e.errors)?;
    }
    Ok(())
}
pub(super) fn run<T: Read + Write>(io: T) -> io::Result<()> {
    run_configs(io, cases())
}
pub(super) fn clean<T: Read + Write>(io: T) -> io::Result<()> {
    run_configs(
        io,
        vec![Config {
            mode: 0,
            log: 20,
            shift: 10,
            rounds: 8,
            seed: 0x1234abcd,
        }],
    )
}
fn run_configs<T: Read + Write>(mut io: T, configs: Vec<Config>) -> io::Result<()> {
    let mut seq = 0u8;
    let mut previous: Option<(Config, Expected)> = None;
    for c in configs {
        let e = expected(c);
        let start = Instant::now();
        io.write_all(&request(seq, 1, c))?;
        io.flush()?;
        // Sleep is outside the device's counters. It avoids a 5-second COM read timeout on long runs.
        std::thread::sleep(
            Duration::from_secs_f64(e.cycles as f64 / 50_000_000.0) + Duration::from_millis(30),
        );
        let summary = decode(&mut io)?;
        check(&summary, seq, c, &e)?;
        seq = seq.wrapping_add(1);
        io.write_all(&request(seq, 2, c))?;
        io.flush()?;
        let repeated = decode(&mut io)?;
        check(&repeated, seq, c, &e)?;
        seq = seq.wrapping_add(1);
        let seed = c.seed;
        println!("{{\"onchip_mode\":{},\"log_batches\":{},\"change_shift\":{},\"kernel_rounds\":{},\"seed\":{seed},\"input_batches\":{},\"input_values\":{},\"cycles\":{},\"inspected_words\":{},\"kernel_jobs\":{},\"forwarded_batches\":{},\"forwarded_words\":{},\"checksum\":{},\"checker_errors\":{},\"nominal_compute_seconds\":{:.9},\"control_and_report_wall_seconds\":{:.6}}}",c.mode,c.log,c.shift,c.rounds,e.batches,e.batches*8,e.cycles,e.inspected,e.jobs,e.event_batches,e.event_words,e.checksum,e.errors,e.cycles as f64/50_000_000.0,start.elapsed().as_secs_f64());
        if c.mode == 0 {
            if let Some((old, b)) = &previous {
                if old.mode == 1
                    && old.log == c.log
                    && old.shift == c.shift
                    && old.rounds == c.rounds
                    && old.seed == c.seed
                {
                    if b.jobs != e.jobs || b.checksum != e.checksum {
                        return Err(invalid("paired useful-work mismatch"));
                    }
                    println!("PAIR PASS log={} shift={} rounds={} baseline_cycles={} filtered_cycles={} cycle_ratio={:.6} inspection_ratio={:.6}",c.log,c.shift,c.rounds,b.cycles,e.cycles,b.cycles as f64/e.cycles as f64,b.inspected as f64/e.inspected as f64);
                }
            }
        }
        previous = Some((c, e));
    }
    println!("ONCHIP SUITE PASS: exact analytical cycles/work counts, all256 final-cell checks, independent host fingerprints, stable query snapshots, and intentional checker faults.");
    Ok(())
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn analytical_cycles_match_literal_scheduler() {
        for log in 5..=9 {
            for shift in 0..=10 {
                for rounds in [1, 4, 8, 16] {
                    for mode in [0, 1] {
                        let c = Config {
                            mode,
                            log,
                            shift,
                            rounds,
                            seed: 1,
                        };
                        assert_eq!(expected(c).cycles, literal_cycles(c), "{c:?}");
                    }
                }
            }
        }
    }
    #[test]
    fn jobs_match_direct_reference() {
        for shift in 0..=10 {
            let c = Config {
                mode: 0,
                log: 10,
                shift,
                rounds: 4,
                seed: 123,
            };
            let e = expected(c);
            let mut count = 0;
            for index in 0..1024 {
                count += u64::from(dirty(index, c).count_ones());
            }
            assert_eq!(e.jobs, count);
            let mut b = c;
            b.mode = 1;
            let baseline = expected(b);
            assert_eq!(baseline.jobs, e.jobs);
            assert_eq!(baseline.checksum, e.checksum);
        }
    }
    #[test]
    fn request_format() {
        let c = Config {
            mode: 0,
            log: 20,
            shift: 10,
            rounds: 8,
            seed: 0x12345678,
        };
        let p = request(7, 1, c);
        assert_eq!(p.len(), 15);
        assert_eq!(crc(&p[2..13]), u16::from_le_bytes([p[13], p[14]]));
    }
}
