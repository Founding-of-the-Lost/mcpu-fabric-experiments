//! Optional GPU oracle experiment; not an RTL simulator or hardware acceptance gate.
use std::{
    ffi::{c_char, c_void, CString},
    mem, ptr,
    time::Instant,
};
#[link(name = "kernel32")]
extern "system" {
    fn LoadLibraryA(name: *const c_char) -> *mut c_void;
    fn GetProcAddress(module: *mut c_void, name: *const c_char) -> *mut c_void;
}
type Status = i32;
fn check(s: Status) -> Result<(), String> {
    if s == 0 {
        Ok(())
    } else {
        Err(format!("CUDA driver error {s}"))
    }
}
macro_rules! load {
    ($lib:expr,$name:literal,$t:ty) => {{
        let n = CString::new($name).unwrap();
        let p = unsafe { GetProcAddress($lib, n.as_ptr()) };
        if p.is_null() {
            return Err(format!("missing {}", $name));
        }
        unsafe { mem::transmute::<*mut c_void, $t>(p) }
    }};
}
fn reference(x: &[u32]) -> u32 {
    let dirty = (x[0] ^ x[1]) & x[2] != 0;
    x[1] | ((dirty as u32) << 16) | (((dirty && x[1] > x[3]) as u32) << 17)
}
fn main() -> Result<(), String> {
    let count = std::env::args()
        .nth(1)
        .map(|s| s.parse::<usize>().map_err(|e| e.to_string()))
        .transpose()?
        .unwrap_or(1 << 20);
    if count == 0 || count > 16 * 1024 * 1024 {
        return Err("count must be 1..16777216".into());
    }
    let dll = CString::new("nvcuda.dll").unwrap();
    let lib = unsafe { LoadLibraryA(dll.as_ptr()) };
    if lib.is_null() {
        return Err("NVIDIA CUDA driver unavailable".into());
    }
    let init = load!(lib, "cuInit", unsafe extern "system" fn(u32) -> Status);
    let device_get = load!(
        lib,
        "cuDeviceGet",
        unsafe extern "system" fn(*mut i32, i32) -> Status
    );
    let ctx_create = load!(
        lib,
        "cuCtxCreate_v2",
        unsafe extern "system" fn(*mut *mut c_void, u32, i32) -> Status
    );
    let module_load = load!(
        lib,
        "cuModuleLoadData",
        unsafe extern "system" fn(*mut *mut c_void, *const c_void) -> Status
    );
    let get_function = load!(
        lib,
        "cuModuleGetFunction",
        unsafe extern "system" fn(*mut *mut c_void, *mut c_void, *const c_char) -> Status
    );
    let alloc = load!(
        lib,
        "cuMemAlloc_v2",
        unsafe extern "system" fn(*mut u64, usize) -> Status
    );
    let h2d = load!(
        lib,
        "cuMemcpyHtoD_v2",
        unsafe extern "system" fn(u64, *const c_void, usize) -> Status
    );
    let d2h = load!(
        lib,
        "cuMemcpyDtoH_v2",
        unsafe extern "system" fn(*mut c_void, u64, usize) -> Status
    );
    let launch = load!(
        lib,
        "cuLaunchKernel",
        unsafe extern "system" fn(
            *mut c_void,
            u32,
            u32,
            u32,
            u32,
            u32,
            u32,
            u32,
            *mut c_void,
            *mut *mut c_void,
            *mut *mut c_void,
        ) -> Status
    );
    let sync = load!(
        lib,
        "cuCtxSynchronize",
        unsafe extern "system" fn() -> Status
    );
    let free = load!(
        lib,
        "cuMemFree_v2",
        unsafe extern "system" fn(u64) -> Status
    );
    let unload = load!(
        lib,
        "cuModuleUnload",
        unsafe extern "system" fn(*mut c_void) -> Status
    );
    let destroy = load!(
        lib,
        "cuCtxDestroy_v2",
        unsafe extern "system" fn(*mut c_void) -> Status
    );
    let start = Instant::now();
    let mut dev = 0;
    let mut ctx = ptr::null_mut();
    let mut module = ptr::null_mut();
    let mut function = ptr::null_mut();
    let mut input = 0u64;
    let mut output = 0u64;
    let ptx = CString::new(include_str!("compare.ptx")).unwrap();
    let name = CString::new("compare_state").unwrap();
    unsafe {
        check(init(0))?;
        check(device_get(&mut dev, 0))?;
        check(ctx_create(&mut ctx, 0, dev))?;
        check(module_load(&mut module, ptx.as_ptr().cast()))?;
        check(get_function(&mut function, module, name.as_ptr()))?;
        check(alloc(&mut input, count * 16))?;
        check(alloc(&mut output, count * 4))?;
    }
    println!("SETUP_MS {:.3}", start.elapsed().as_secs_f64() * 1000.);
    let mut data = vec![0u32; count * 4];
    let mut actual = vec![0u32; count];
    let mut expected = vec![0u32; count];
    for percent in [0usize, 1, 50, 100] {
        let mut seed = 0x4d435055u32;
        for (i, x) in data.chunks_exact_mut(4).enumerate() {
            seed ^= seed << 13;
            seed ^= seed >> 17;
            seed ^= seed << 5;
            x[0] = seed & 65535;
            x[1] = if i % 100 < percent {
                x[0] ^ ((seed >> 16) | 1)
            } else {
                x[0]
            };
            x[2] = if i % 7 == 0 {
                0
            } else {
                0x00ffu32.rotate_left((i % 2 * 8) as u32)
            };
            x[3] = (i as u32 * 17) & 65535;
        }
        let t = Instant::now();
        for (x, y) in data.chunks_exact(4).zip(expected.iter_mut()) {
            *y = reference(x);
        }
        let cpu = t.elapsed().as_secs_f64() * 1000.;
        let t = Instant::now();
        unsafe {
            check(h2d(input, data.as_ptr().cast(), count * 16))?;
        }
        let upload = t.elapsed().as_secs_f64() * 1000.;
        let mut n = count as u32;
        let mut args = [
            (&mut input as *mut u64).cast::<c_void>(),
            (&mut output as *mut u64).cast::<c_void>(),
            (&mut n as *mut u32).cast::<c_void>(),
        ];
        let t = Instant::now();
        unsafe {
            check(launch(
                function,
                n.div_ceil(256),
                1,
                1,
                256,
                1,
                1,
                0,
                ptr::null_mut(),
                args.as_mut_ptr(),
                ptr::null_mut(),
            ))?;
            check(sync())?;
        }
        let dispatch = t.elapsed().as_secs_f64() * 1000.;
        let t = Instant::now();
        unsafe {
            check(d2h(actual.as_mut_ptr().cast(), output, count * 4))?;
        }
        let download = t.elapsed().as_secs_f64() * 1000.;
        if let Some(i) = actual.iter().zip(&expected).position(|(a, b)| a != b) {
            return Err(format!("GPU mismatch at {i}"));
        }
        actual[count / 2] ^= 1;
        if actual == expected {
            return Err("fault control escaped".into());
        }
        actual[count / 2] ^= 1;
        println!("GPU_REFERENCE_PASS count={count} changed_percent={percent} cpu_reference_ms={cpu:.3} upload_ms={upload:.3} launch_sync_ms={dispatch:.3} download_ms={download:.3} fault_detected=true");
    }
    unsafe {
        check(free(input))?;
        check(free(output))?;
        check(unload(module))?;
        check(destroy(ctx))?;
    }
    println!("ALL_GPU_REFERENCE_PASS scope=software_oracle_only");
    Ok(())
}
#[cfg(test)]
mod tests {
    use super::reference;
    #[test]
    fn semantics() {
        assert_eq!(reference(&[1, 1, 65535, 0]), 1);
        assert_eq!(reference(&[1, 3, 0, 0]), 3);
        assert_eq!(reference(&[1, 3, 65535, 2]), 3 | (3 << 16));
        assert_eq!(reference(&[1, 3, 65535, 3]), 3 | (1 << 16));
    }
}
