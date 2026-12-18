use super::*;
fn send<T: Read + Write>(
    r: &mut Runner<T>,
    name: &str,
    reset: bool,
    bypass: bool,
    mask: u32,
    items: &[Item],
) -> io::Result<Vec<Event>> {
    r.check(name, reset, bypass, mask, items, Duration::ZERO)
}
fn reject<T: Read + Write>(
    r: &mut Runner<T>,
    packet: &[u8],
    status: u8,
    expected_sequence: u8,
) -> io::Result<()> {
    let saved = r.seq;
    r.seq = expected_sequence;
    let response = r.transact(packet, Duration::ZERO)?;
    r.seq = saved.wrapping_add(1);
    if response.status != status || response.accepted != 0 || !response.events.is_empty() {
        return Err(invalid(&format!(
            "audit rejected frame: {response:?}, expected status {status}"
        )));
    }
    r.checks += 1;
    Ok(())
}
fn reseal(packet: &mut Vec<u8>) {
    packet.truncate(packet.len() - 2);
    append_crc(packet);
}
fn progress<T>(r: &Runner<T>, label: &str) {
    println!(
        "AUDIT PASS {label}: requests={} input_values={} serial_seconds={:.3}",
        r.checks,
        r.values,
        r.wall.as_secs_f64()
    );
}
fn flush_pairs<T: Read + Write>(
    r: &mut Runner<T>,
    pending: &mut Vec<Item>,
    expected: &mut Vec<Event>,
    mask: u32,
) -> io::Result<()> {
    if pending.is_empty() {
        return Ok(());
    }
    let events = send(r, "closed-form bit test", false, false, mask, pending)?;
    if events != *expected {
        return Err(invalid("closed-form bitplane oracle disagrees"));
    }
    pending.clear();
    expected.clear();
    Ok(())
}
pub(super) fn run<T: Read + Write>(io: T) -> io::Result<()> {
    let mut r = Runner {
        io,
        model: Model::default(),
        seq: 0,
        checks: 0,
        values: 0,
        input_bytes: 0,
        output_bytes: 0,
        wall: Duration::ZERO,
    };
    let start = Instant::now();
    let zeros = rows();
    send(&mut r, "initialize", true, false, u32::MAX, &zeros)?;
    let mut pending = Vec::new();
    let mut expected = Vec::new();
    for address in 0..32u8 {
        for lane in 0..8u8 {
            for bit in 0..32 {
                let mut values = [0; 8];
                values[lane as usize] = 1u32 << bit;
                let index = pending.len() as u8;
                pending.push(Item { address, values });
                pending.push(Item {
                    address,
                    values: [0; 8],
                });
                expected.push(Event {
                    index,
                    address,
                    lanes: vec![(lane, 1u32 << bit)],
                });
                expected.push(Event {
                    index: index + 1,
                    address,
                    lanes: vec![(lane, 0)],
                });
                if pending.len() == 32 {
                    flush_pairs(&mut r, &mut pending, &mut expected, u32::MAX)?;
                }
            }
        }
        if address % 4 == 3 {
            progress(
                &r,
                &format!("all32 bits/eight lanes through address{address}"),
            );
        }
    }
    progress(&r, "exhaustive8192 address/lane/bit pairs, both directions");
    for selected in 0..32 {
        let mask = 1u32 << selected;
        for lane in 0..8u8 {
            for bit in 0..32 {
                let address = ((bit + selected) % 32) as u8;
                let mut values = [0; 8];
                values[lane as usize] = 1u32 << bit;
                let index = pending.len() as u8;
                pending.push(Item { address, values });
                pending.push(Item {
                    address,
                    values: [0; 8],
                });
                if selected == bit {
                    expected.push(Event {
                        index,
                        address,
                        lanes: vec![(lane, 1u32 << bit)],
                    });
                    expected.push(Event {
                        index: index + 1,
                        address,
                        lanes: vec![(lane, 0)],
                    });
                }
                if pending.len() == 32 {
                    flush_pairs(&mut r, &mut pending, &mut expected, mask)?;
                }
            }
        }
        if selected % 8 == 7 {
            progress(
                &r,
                &format!("mask/input-bit truth table through mask bit{selected}"),
            );
        }
    }
    progress(&r, "32x32 mask/input-bit matrix for every lane");
    for bitmap in 0..256u16 {
        let mut values = [0; 8];
        for (lane, value) in values.iter_mut().enumerate() {
            if bitmap & (1 << lane) != 0 {
                *value = u32::MAX;
            }
        }
        let pair = [
            Item { address: 0, values },
            Item {
                address: 0,
                values: [0; 8],
            },
        ];
        let events = send(&mut r, "every lane bitmap", false, false, u32::MAX, &pair)?;
        if bitmap == 0 {
            if !events.is_empty() {
                return Err(invalid("zero lane bitmap emitted"));
            }
        } else {
            for event in &events {
                let mut actual = 0u16;
                for &(lane, _) in &event.lanes {
                    actual |= 1 << lane;
                }
                if actual != bitmap {
                    return Err(invalid("lane bitmap mismatch"));
                }
            }
            if events.len() != 2 {
                return Err(invalid("transition pair missing"));
            }
        }
    }
    for size in 1..=32 {
        let items: Vec<_> = (0..size)
            .map(|i| Item {
                address: ((31 - i) % 32) as u8,
                values: [(size * 999 + i) as u32; 8],
            })
            .collect();
        send(
            &mut r,
            "all legal batch sizes",
            true,
            false,
            u32::MAX,
            &items,
        )?;
    }
    progress(&r, "all256 lane bitmaps and all32 legal batch sizes");
    let sentinel: Vec<_> = (0..32)
        .map(|address| Item {
            address,
            values: [0x87654321u32.wrapping_add(u32::from(address)); 8],
        })
        .collect();
    let bad_item = [Item {
        address: 0,
        values: [0; 8],
    }];
    send(&mut r, "sentinel", true, false, u32::MAX, &sentinel)?;
    let template = frame(0, true, false, u32::MAX, &bad_item);
    for index in (2..template.len()).filter(|i| *i != 4 && *i != 10) {
        for bit in 0..8 {
            let mut p = frame(r.seq, true, false, u32::MAX, &bad_item);
            p[index] ^= 1 << bit;
            let sequence = r.seq;
            reject(&mut r, &p, 1, sequence)?;
        }
        if index % 8 == 0 {
            send(
                &mut r,
                "corruption preserves all state",
                false,
                false,
                u32::MAX,
                &sentinel,
            )?;
        }
    }
    send(
        &mut r,
        "all CRC faults preserve state",
        false,
        false,
        u32::MAX,
        &sentinel,
    )?;
    for value in 0..=255u16 {
        for (field, valid) in [(2, 2), (3, 1)] {
            if value != valid {
                let mut p = frame(r.seq, true, false, u32::MAX, &bad_item);
                p[field] = value as u8;
                reseal(&mut p);
                let sequence = r.seq;
                reject(&mut r, &p, 2, sequence)?;
            }
        }
        if value > 3 {
            let mut p = frame(r.seq, true, false, u32::MAX, &bad_item);
            p[5] = value as u8;
            reseal(&mut p);
            let sequence = r.seq;
            reject(&mut r, &p, 2, sequence)?;
        }
        if value > 31 {
            let mut p = frame(r.seq, true, false, u32::MAX, &bad_item);
            p[11] = value as u8;
            reseal(&mut p);
            let sequence = r.seq;
            reject(&mut r, &p, 2, sequence)?;
        }
        if value == 0 || value > 32 {
            let mut p = frame(r.seq, true, false, u32::MAX, &bad_item);
            p[10] = value as u8;
            p.truncate(11);
            let sequence = r.seq;
            reject(&mut r, &p, 2, sequence)?;
        }
        if value % 32 == 31 {
            send(
                &mut r,
                "invalid fields preserve all state",
                false,
                false,
                u32::MAX,
                &sentinel,
            )?;
        }
    }
    progress(
        &r,
        "single-bit corruption plus every invalid version/command/flag/address/count value",
    );
    for length in 2..1069 {
        let p = frame(r.seq, true, false, u32::MAX, &zeros);
        let expected_sequence = if length >= 5 { r.seq } else { 0 };
        reject(&mut r, &p[..length], 3, expected_sequence)?;
        if length % 64 == 0 {
            send(
                &mut r,
                "truncation preserves all state",
                false,
                false,
                u32::MAX,
                &sentinel,
            )?;
            progress(&r, &format!("every truncated prefix through byte{length}"));
        }
    }
    send(
        &mut r,
        "final truncation preserved all state",
        false,
        false,
        u32::MAX,
        &sentinel,
    )?;
    progress(&r, "every incomplete prefix of a maximum-size request");
    for mut seed in [0x00000001u32, 0xffffffff, 0x80000000, 0x13579bdf] {
        let original_seed = seed;
        let mut observed = [[0u32; 8]; 32];
        for batch in 0..512 {
            let mut items = Vec::new();
            for _ in 0..32 {
                let address = (random(&mut seed) % 32) as u8;
                let mut values = observed[address as usize];
                for value in &mut values {
                    if random(&mut seed) % 16 == 0 {
                        *value = random(&mut seed);
                    }
                }
                observed[address as usize] = values;
                items.push(Item { address, values });
            }
            let mask = match batch % 8 {
                0 => 0,
                1 => u32::MAX,
                2 => 0xaaaaaaaa,
                3 => 0x55555555,
                4 => 1,
                5 => 0x80000000,
                _ => random(&mut seed),
            };
            send(
                &mut r,
                "long randomized soak",
                batch % 37 == 0,
                batch % 13 == 0,
                mask,
                &items,
            )?;
            if batch % 128 == 127 {
                progress(&r, &format!("seed{original_seed:08x} batch{batch}"));
            }
        }
    }
    progress(&r, "four-seed long hardware soak");
    println!("{{\"audit_requests\":{},\"audit_input_values\":{},\"request_bytes\":{},\"response_bytes\":{},\"serial_seconds\":{:.6},\"elapsed_seconds\":{:.6},\"bitplane_pairs\":8192,\"mask_bit_lane_pairs\":8192,\"lane_bitmaps\":256,\"truncation_boundaries\":1067,\"soak_updates\":65536}}",r.checks,r.values,r.input_bytes,r.output_bytes,r.wall.as_secs_f64(),start.elapsed().as_secs_f64());
    Ok(())
}
fn timed_sample(mut action: impl FnMut() -> u64) -> f64 {
    let start = Instant::now();
    let mut count = 0u64;
    while start.elapsed() < Duration::from_millis(50) {
        for _ in 0..32 {
            black_box(action());
            count += 1;
        }
    }
    start.elapsed().as_nanos() as f64 / count as f64
}
fn median(samples: &mut [f64]) -> f64 {
    samples.sort_by(f64::total_cmp);
    (samples[3] + samples[4]) / 2.0
}
pub(super) fn bench_grid<T: Read + Write>(io: T) -> io::Result<()> {
    let mut r = Runner {
        io,
        model: Model::default(),
        seq: 0,
        checks: 0,
        values: 0,
        input_bytes: 0,
        output_bytes: 0,
        wall: Duration::ZERO,
    };
    for (name, period) in [
        ("unchanged", usize::MAX),
        ("rare", 1024),
        ("sparse", 64),
        ("mixed", 8),
        ("dense", 1),
    ] {
        let mut seed = 0x1357abcd;
        let mut state = [[0u32; 8]; 32];
        let mut items = Vec::new();
        for index in 0..2048 {
            let address = (index % 32) as u8;
            if index >= 32 && index % period == 0 {
                for value in &mut state[address as usize] {
                    *value = random(&mut seed);
                }
            }
            items.push(Item {
                address,
                values: state[address as usize],
            });
        }
        let input_start = r.input_bytes;
        let output_start = r.output_bytes;
        let wall_start = r.wall;
        let mut actual = Vec::new();
        for (batch, data) in items.chunks(32).enumerate() {
            for event in send(
                &mut r,
                "workload density grid",
                batch == 0,
                false,
                u32::MAX,
                data,
            )? {
                for (lane, value) in event.lanes {
                    actual.push((event.address, lane, value));
                }
            }
        }
        if baseline(&items) != prepared(&actual) {
            return Err(invalid("density grid consumer mismatch"));
        }
        let mut cpu = Vec::new();
        let mut filtered = Vec::new();
        for round in 0..8 {
            if round % 2 == 0 {
                cpu.push(timed_sample(|| baseline(black_box(&items))));
                filtered.push(timed_sample(|| prepared(black_box(&actual))));
            } else {
                filtered.push(timed_sample(|| prepared(black_box(&actual))));
                cpu.push(timed_sample(|| baseline(black_box(&items))));
            }
        }
        let c = median(&mut cpu);
        let f = median(&mut filtered);
        println!("{{\"density_case\":\"{name}\",\"input_values\":{},\"output_values\":{},\"request_bytes\":{},\"response_bytes\":{},\"uart_seconds\":{:.6},\"cpu_median_ns\":{c:.2},\"prepared_median_ns\":{f:.2},\"cpu_min_ns\":{:.2},\"cpu_max_ns\":{:.2},\"prepared_min_ns\":{:.2},\"prepared_max_ns\":{:.2},\"reference_over_prepared\":{:.3}}}",items.len()*8,actual.len(),r.input_bytes-input_start,r.output_bytes-output_start,(r.wall-wall_start).as_secs_f64(),cpu[0],cpu[7],filtered[0],filtered[7],c/f);
    }
    println!("DENSITY GRID PASS: all physical payloads and CPU consumer digests match. Alternating-order8x50ms component trials; UART timing separate; no whole-system or energy claim.");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    fn maximum_reply() -> Vec<u8> {
        let mut p = vec![0x4d, 0x43, 2, 1, 0, 32, 32, 0];
        for index in 0..32 {
            p.extend([index, index, 0xff]);
            for lane in 0..8u32 {
                p.extend((lane * 0x12345 + u32::from(index)).to_le_bytes());
            }
        }
        append_crc(&mut p);
        p
    }
    #[test]
    fn every_reply_prefix_rejected() {
        let p = maximum_reply();
        assert_eq!(p.len(), 1130);
        for length in 0..p.len() {
            assert!(reply(&mut &p[..length]).is_err(), "prefix {length}");
        }
        assert_eq!(reply(&mut &p[..]).unwrap().events.len(), 32);
    }
    #[test]
    fn every_response_single_bit_fault_rejected() {
        let original = maximum_reply();
        for offset in 0..original.len() {
            for bit in 0..8 {
                let mut p = original.clone();
                p[offset] ^= 1 << bit;
                assert!(reply(&mut &p[..]).is_err(), "offset {offset} bit {bit}");
            }
        }
    }
    #[test]
    fn bounded_random_decoder() {
        let mut seed = 0x712369ab;
        for _ in 0..10000 {
            let size = (random(&mut seed) % 1200) as usize;
            let p: Vec<_> = (0..size).map(|_| random(&mut seed) as u8).collect();
            let _ = reply(&mut &p[..]);
        }
    }
    #[test]
    fn consumer_fast_path_matches_full_model() {
        let mut seed = 0x1234abcd;
        let mut model = Model::default();
        let mut data = Vec::new();
        let mut values = [[0; 8]; 32];
        for _ in 0..8192 {
            let address = (random(&mut seed) % 32) as u8;
            let lane = (random(&mut seed) % 8) as usize;
            if random(&mut seed) % 8 == 0 {
                values[address as usize][lane] = random(&mut seed);
            }
            data.push(Item {
                address,
                values: values[address as usize],
            });
        }
        let mut events = Vec::new();
        for batch in data.chunks(32) {
            for event in model.apply(false, false, u32::MAX, batch) {
                for (lane, value) in event.lanes {
                    events.push((event.address, lane, value));
                }
            }
        }
        assert_eq!(baseline(&data), prepared(&events));
    }
    #[test]
    fn structured_valid_reply_fuzz() {
        let mut seed = 0x1987abcd;
        for _ in 0..10000 {
            let count = (1 + random(&mut seed) % 32) as u8;
            let mut events = Vec::new();
            let mut body = Vec::new();
            for index in 0..count {
                if random(&mut seed) % 3 == 0 {
                    continue;
                }
                let address = (random(&mut seed) % 32) as u8;
                let mask = (random(&mut seed) as u8) | 1;
                body.extend([index, address, mask]);
                let mut lanes = Vec::new();
                for lane in 0..8 {
                    if mask & (1 << lane) != 0 {
                        let value = random(&mut seed);
                        body.extend(value.to_le_bytes());
                        lanes.push((lane, value));
                    }
                }
                events.push(Event {
                    index,
                    address,
                    lanes,
                });
            }
            let seq = random(&mut seed) as u8;
            let mut bytes = vec![0x4d, 0x43, 2, seq, 0, count, events.len() as u8, 0];
            bytes.extend(body);
            append_crc(&mut bytes);
            let decoded = reply(&mut &bytes[..]).unwrap();
            assert_eq!(decoded.seq, seq);
            assert_eq!(decoded.accepted, count);
            assert_eq!(decoded.events, events);
        }
    }
    #[test]
    fn valid_crc_cannot_hide_invalid_metadata() {
        let mut empty_success = vec![0x4d, 0x43, 2, 9, 0, 0, 0, 0];
        append_crc(&mut empty_success);
        assert!(reply(&mut &empty_success[..]).is_err());
        for (field, value) in [(4, 4), (5, 33), (6, 33), (7, 1), (8, 32), (9, 32), (10, 0)] {
            let mut bytes = maximum_reply();
            bytes[field] = value;
            reseal(&mut bytes);
            assert!(reply(&mut &bytes[..]).is_err(), "field{field} value{value}");
        }
        let mut duplicate = maximum_reply();
        duplicate[8 + 35] = 0;
        reseal(&mut duplicate);
        assert!(reply(&mut &duplicate[..]).is_err());
        let mut reverse = maximum_reply();
        reverse[8] = 1;
        reverse[8 + 35] = 0;
        reseal(&mut reverse);
        assert!(reply(&mut &reverse[..]).is_err());
        for status in 1..=3 {
            let mut bytes = vec![0x4d, 0x43, 2, 9, status, 1, 0, 0];
            append_crc(&mut bytes);
            assert!(reply(&mut &bytes[..]).is_err());
        }
    }
}
