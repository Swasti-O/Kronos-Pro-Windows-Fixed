#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use serde::Serialize;
use std::sync::Mutex;
use sysinfo::{Components, Disks, Networks, System};
use tauri::{
    menu::{Menu, MenuItem},
    tray::TrayIconBuilder,
    Emitter, Manager, State,
};

#[derive(Serialize, Clone, Default)]
struct Telemetry {
    cpu: f32,
    ram: f32,
    bat: f32,
    has_bat: bool,
    bat_discharging: bool,
    temp: f32,
    net_bytes: u64,
    disk_bytes: u64,
}

struct SysState(Mutex<(System, Networks, Disks, Components)>);

#[tauri::command]
fn get_telemetry(state: State<SysState>) -> Telemetry {
    let mut guard = state.0.lock().unwrap();
    let (sys, nets, disks, comps) = &mut *guard;

    sys.refresh_cpu_usage();
    sys.refresh_memory();
    nets.refresh(true);
    disks.refresh(true);
    comps.refresh(true);

    let cpu = sys.global_cpu_usage() / 100.0;
    let ram = if sys.total_memory() > 0 {
        sys.used_memory() as f32 / sys.total_memory() as f32
    } else {
        0.0
    };

    let mut net_bytes = 0u64;
    for (_, data) in nets.iter() {
        net_bytes += data.received() + data.transmitted();
    }

    let mut disk_bytes = 0u64;
    for d in disks.iter() {
        let u = d.usage();
        disk_bytes += u.read_bytes + u.written_bytes;
    }

    let mut max_temp = 0.0f32;
    for c in comps.iter() {
        if let Some(t) = c.temperature() {
            if t > max_temp && t < 130.0 {
                max_temp = t;
            }
        }
    }

    let (mut bat, mut has_bat, mut bat_discharging) = (1.0f32, false, false);
    if let Ok(mgr) = battery::Manager::new() {
        if let Ok(mut batteries) = mgr.batteries() {
            if let Some(Ok(b)) = batteries.next() {
                has_bat = true;
                bat = b.state_of_charge().value;
                bat_discharging = b.state() == battery::State::Discharging;
            }
        }
    }

    Telemetry {
        cpu: cpu.clamp(0.0, 1.0),
        ram: ram.clamp(0.0, 1.0),
        bat: bat.clamp(0.0, 1.0),
        has_bat,
        bat_discharging,
        temp: max_temp,
        net_bytes,
        disk_bytes,
    }
}

fn main() {
    let mut sys = System::new_all();
    sys.refresh_all();
    let nets = Networks::new_with_refreshed_list();
    let disks = Disks::new_with_refreshed_list();
    let comps = Components::new_with_refreshed_list();

    tauri::Builder::default()
        .manage(SysState(Mutex::new((sys, nets, disks, comps))))
        .invoke_handler(tauri::generate_handler![get_telemetry])
        .setup(|app| {
            let drag_i = MenuItem::with_id(app, "toggle_drag", "Toggle Drag & Drop Layout Mode", true, None::<&str>)?;
            let cfg_i = MenuItem::with_id(app, "open_cfg", "Configure Kronos Pro", true, None::<&str>)?;
            let quit_i = MenuItem::with_id(app, "quit", "Quit Kronos Pro", true, None::<&str>)?;
            let menu = Menu::with_items(app, &[&drag_i, &cfg_i, &quit_i])?;

            let _tray = TrayIconBuilder::new()
                .menu(&menu)
                .on_menu_event(|app, event| match event.id.as_ref() {
                    "toggle_drag" => {
                        let _ = app.emit("toggle-drag-mode", ());
                    }
                    "open_cfg" => {
                        let _ = app.emit("open-settings", ());
                    }
                    "quit" => {
                        app.exit(0);
                    }
                    _ => {}
                })
                .build(app)?;

            if let Some(win) = app.get_webview_window("main") {
                let _ = win.set_ignore_cursor_events(false);
            }
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error while running Kronos Pro Windows");
}
