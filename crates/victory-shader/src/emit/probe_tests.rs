//! Not a test of the translator: what the host's compiler makes of DXIL.
//! `VICTORY_PROBE=<folder>` and `--ignored probe`: each `.dxil` there (a
//! compute program with a constant buffer `b0` of four dwords and a raw
//! buffer, slot 0 of the view heap) is run on the card. `sem*` programs are
//! given the bits of 0.0, infinity, -0.0 and a NaN and what they store is
//! printed; of the others the time is (several runs of 4096 groups).

use super::HostShader;
use super::host::{Dispatch, Host, Root, View};
use crate::native::{HwStage, RootType};

/// A tool: `VICTORY_REFUSED=<container>,...` and `--ignored refused`: each console compute
/// container (as `VICTORY_SHADER_SAVE` writes them, `<hash>.compute.cdxil`) translated as a
/// run does and with its group-shared atomics as compare-exchange loops
/// ([`super::with_lds_exchanges`]), and a host pipeline made of each; what the card said is
/// printed. For a pipeline a run logged as refused.
#[test]
#[ignore = "a tool: VICTORY_REFUSED=<container>,..."]
fn refused() {
    let Ok(list) = std::env::var("VICTORY_REFUSED") else { return };
    let host = Host::new(false).expect("a card");
    super::set_host_max_wave(32);
    for path in list.split(',').filter(|p| !p.is_empty()) {
        let bytes = std::fs::read(path).expect("the container");
        // (The capture names each file by the hash runs give the program, which settings
        // that name programs go by.)
        let name = std::path::Path::new(path).file_name().unwrap_or_default().to_string_lossy();
        let hash: String = name.chars().take(16).collect();
        for exchanges in [false, true] {
            let run = || super::with_program(&hash[..16], || super::translate(&bytes));
            let made = if exchanges { super::with_lds_exchanges(run) } else { run() };
            let form = if exchanges { "compare-exchange loops" } else { "as translated" };
            match made {
                Ok(shader) => match host.compute_pipeline(&shader) {
                    Ok(_) => println!("{} {form}: pipeline made", &hash[..16]),
                    Err(e) => println!("{} {form}: pipeline refused: {e}", &hash[..16]),
                },
                Err(e) => println!("{} {form}: does not translate: {e}", &hash[..16]),
            }
        }
    }
}

#[test]
#[ignore = "a tool: VICTORY_PROBE=<folder>"]
fn probe() {
    let Some(folder) = std::env::var_os("VICTORY_PROBE") else { return };
    let host = Host::new(false).expect("a card");
    let mut files: Vec<_> = std::fs::read_dir(folder)
        .expect("the folder")
        .filter_map(|e| Some(e.ok()?.path()))
        .filter(|p| p.extension().is_some_and(|e| e == "dxil"))
        .collect();
    files.sort();
    for file in files {
        let name = file.file_stem().unwrap_or_default().to_string_lossy().into_owned();
        let shader = HostShader {
            stage: HwStage::Cs,
            dxil: std::fs::read(&file).expect("the file"),
            user_data: (0..4)
                .map(|n| super::UserData { index: n, slot: 0, root: RootType::Constants, dword: n })
                .collect(),
            samplers: Vec::new(),
            static_samplers: Vec::new(),
            root_cbvs: Vec::new(),
            root_srvs: Vec::new(),
            root_uavs: Vec::new(),
            root_indexed_views: Vec::new(),
        };
        let (root, pso) = match host.compute_pipeline(&shader) {
            Ok(made) => made,
            Err(e) => {
                println!("{name}: {e}");
                continue;
            }
        };
        let run = |constants: [u32; 4], groups: u32| {
            let began = std::time::Instant::now();
            let out = host
                .dispatch(
                    &root,
                    &pso,
                    &Dispatch {
                        roots: vec![(0, Root::Constants(constants.to_vec()))],
                        views: &[View::RawUav(64)],
                        samplers: &[],
                        groups: [groups, 1, 1],
                    },
                )
                .expect("a dispatch");
            (out[0].clone(), began.elapsed().as_secs_f64() * 1e3)
        };
        if name.starts_with("sem") {
            let (out, _) = run([0, 0x7F80_0000, 0x8000_0000, 0x7FC0_0000], 1);
            for (n, x) in out.iter().enumerate().take(40) {
                println!("{name} {n:>2}: {x:08x} {}", f32::from_bits(*x));
            }
            continue;
        }
        let constants = [0.37f32.to_bits(), 0.11f32.to_bits(), 16384, 0];
        run(constants, 64);
        let mut times: Vec<f64> = (0..9).map(|_| run(constants, 4096).1).collect();
        times.sort_by(f64::total_cmp);
        println!("{name}: {:.2} ms (least {:.2})", times[times.len() / 2], times[0]);
    }
}
