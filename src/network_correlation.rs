//! Lightweight local correlation between active microphone/camera processes
//! and observable TCP/UDP socket metadata.
//!
//! Strict privacy guarantees:
//! - Metadata ONLY (socket counts & protocols per owning PID).
//! - NO packet inspection, NO audio/video capture, NO external transmission, NO driver.
//! - Simultaneous network activity is NEVER proof of audio or video transmission.

use crate::model::{Access, Activity};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

pub const CORRELATION_DISCLAIMER: &str =
    "Simultaneous network activity does not prove audio or video transmission. Only local socket metadata (counts and protocols) is inspected; no packet content is ever read.";

#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct ProcessSocketSummary {
    pub tcp_established: usize,
    pub tcp_listening: usize,
    pub udp_sockets: usize,
    pub remote_endpoints: usize,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct CorrelatedProcess {
    pub pid: u32,
    pub application: String,
    pub friendly_name: String,
    pub resources: Vec<String>,
    pub sockets: Option<ProcessSocketSummary>,
    pub status: &'static str,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct NetworkCorrelationReport {
    pub enabled: bool,
    pub supported: bool,
    pub mechanism: &'static str,
    pub disclaimer: &'static str,
    pub observed_at: String,
    pub processes: Vec<CorrelatedProcess>,
}

/// Builds a lightweight correlation report for currently confirmed active accesses.
pub fn correlate_active(accesses: &[Access], enabled: bool) -> NetworkCorrelationReport {
    let observed_at = chrono::Utc::now().to_rfc3339();
    if !enabled {
        return NetworkCorrelationReport {
            enabled: false,
            supported: platform_supported(),
            mechanism: platform_mechanism(),
            disclaimer: CORRELATION_DISCLAIMER,
            observed_at,
            processes: Vec::new(),
        };
    }

    let mut by_pid: BTreeMap<u32, (String, BTreeSet<String>)> = BTreeMap::new();
    for access in accesses {
        if access.activity != Activity::Active {
            continue;
        }
        let Some(pid) = access.pid else {
            continue;
        };
        let entry = by_pid
            .entry(pid)
            .or_insert_with(|| (access.application.clone(), BTreeSet::new()));
        entry.1.insert(access.resource.wire_name().to_owned());
    }

    let snapshot = if by_pid.is_empty() {
        Ok(BTreeMap::new())
    } else {
        query_sockets_by_pid(by_pid.keys().copied().collect())
    };

    let (supported, processes) = match snapshot {
        Ok(table) => (
            platform_supported(),
            by_pid
                .into_iter()
                .map(|(pid, (app, resources))| {
                    let friendly = crate::app_names::friendly_app_name(&app);
                    let sockets = table.get(&pid).cloned();
                    let status = match &sockets {
                        Some(s) if s.tcp_established > 0 || s.udp_sockets > 0 => {
                            "simultaneous_network_activity"
                        }
                        Some(_) => "no_remote_socket_observed",
                        None => "unavailable",
                    };
                    CorrelatedProcess {
                        pid,
                        application: app,
                        friendly_name: friendly,
                        resources: resources.into_iter().collect(),
                        sockets,
                        status,
                    }
                })
                .collect(),
        ),
        Err(_) => (
            false,
            by_pid
                .into_iter()
                .map(|(pid, (app, resources))| CorrelatedProcess {
                    pid,
                    application: app.clone(),
                    friendly_name: crate::app_names::friendly_app_name(&app),
                    resources: resources.into_iter().collect(),
                    sockets: None,
                    status: "unavailable",
                })
                .collect(),
        ),
    };

    NetworkCorrelationReport {
        enabled: true,
        supported,
        mechanism: platform_mechanism(),
        disclaimer: CORRELATION_DISCLAIMER,
        observed_at,
        processes,
    }
}

fn platform_supported() -> bool {
    cfg!(any(windows, target_os = "linux"))
}

fn platform_mechanism() -> &'static str {
    if cfg!(windows) {
        "windows_iphlpapi_socket_table"
    } else if cfg!(target_os = "linux") {
        "linux_proc_net_socket_metadata"
    } else {
        "unavailable_without_privileges"
    }
}

#[cfg(windows)]
fn query_sockets_by_pid(pids: Vec<u32>) -> Result<BTreeMap<u32, ProcessSocketSummary>, ()> {
    use std::ffi::c_void;
    const AF_INET: u32 = 2;
    const AF_INET6: u32 = 23;
    const TCP_TABLE_OWNER_PID_ALL: i32 = 5;
    const UDP_TABLE_OWNER_PID: i32 = 1;
    const MIB_TCP_STATE_LISTEN: u32 = 2;
    const MIB_TCP_STATE_ESTAB: u32 = 5;
    const ERROR_INSUFFICIENT_BUFFER: u32 = 122;

    #[link(name = "iphlpapi")]
    unsafe extern "system" {
        fn GetExtendedTcpTable(
            p_tcp_table: *mut c_void,
            pdw_size: *mut u32,
            b_order: i32,
            ul_af: u32,
            table_class: i32,
            reserved: u32,
        ) -> u32;
        fn GetExtendedUdpTable(
            p_udp_table: *mut c_void,
            pdw_size: *mut u32,
            b_order: i32,
            ul_af: u32,
            table_class: i32,
            reserved: u32,
        ) -> u32;
    }

    #[repr(C)]
    #[derive(Clone, Copy)]
    struct TcpRow4 {
        state: u32,
        local_addr: u32,
        local_port: u32,
        remote_addr: u32,
        remote_port: u32,
        owning_pid: u32,
    }
    #[repr(C)]
    #[derive(Clone, Copy)]
    struct TcpRow6 {
        local_addr: [u8; 16],
        local_scope_id: u32,
        local_port: u32,
        remote_addr: [u8; 16],
        remote_scope_id: u32,
        remote_port: u32,
        state: u32,
        owning_pid: u32,
    }
    #[repr(C)]
    #[derive(Clone, Copy)]
    struct UdpRow4 {
        local_addr: u32,
        local_port: u32,
        owning_pid: u32,
    }
    #[repr(C)]
    #[derive(Clone, Copy)]
    struct UdpRow6 {
        local_addr: [u8; 16],
        local_scope_id: u32,
        local_port: u32,
        owning_pid: u32,
    }

    let wanted: BTreeSet<u32> = pids.into_iter().collect();
    let mut out: BTreeMap<u32, ProcessSocketSummary> = wanted
        .iter()
        .map(|&pid| (pid, ProcessSocketSummary::default()))
        .collect();
    let mut endpoints: BTreeMap<u32, BTreeSet<(u8, Vec<u8>, u16)>> = BTreeMap::new();

    let is_loopback_v4 = |addr_le: u32| addr_le.to_ne_bytes()[0] == 127 || addr_le == 0;
    let is_loopback_v6 = |addr: [u8; 16]| {
        addr == [0; 16] || addr == [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]
    };

    // Helper for bounded retry allocation.
    fn fetch_table<F: Fn(*mut c_void, *mut u32) -> u32>(call: F) -> Option<Vec<u8>> {
        let mut size = 0u32;
        let rc = call(std::ptr::null_mut(), &mut size);
        if rc != ERROR_INSUFFICIENT_BUFFER && rc != 0 {
            return None;
        }
        if size == 0 || size > 16 * 1024 * 1024 {
            return None;
        }
        let mut buf = vec![0u8; size as usize + 1024];
        let mut buf_len = buf.len() as u32;
        let rc2 = call(buf.as_mut_ptr() as *mut c_void, &mut buf_len);
        if rc2 != 0 {
            return None;
        }
        Some(buf)
    }

    if let Some(buf) = fetch_table(|p, s| unsafe {
        GetExtendedTcpTable(p, s, 0, AF_INET, TCP_TABLE_OWNER_PID_ALL, 0)
    }) && buf.len() >= 4
    {
        let count = u32::from_ne_bytes(buf[0..4].try_into().unwrap()) as usize;
        let row_sz = std::mem::size_of::<TcpRow4>();
        for i in 0..count {
            let off = 4 + i * row_sz;
            if off + row_sz > buf.len() {
                break;
            }
            let row = unsafe { std::ptr::read_unaligned(buf.as_ptr().add(off) as *const TcpRow4) };
            if let Some(sum) = out.get_mut(&row.owning_pid) {
                if row.state == MIB_TCP_STATE_LISTEN {
                    sum.tcp_listening += 1;
                } else if row.state == MIB_TCP_STATE_ESTAB && !is_loopback_v4(row.remote_addr) {
                    sum.tcp_established += 1;
                    let port = u16::from_be((row.remote_port & 0xffff) as u16);
                    endpoints.entry(row.owning_pid).or_default().insert((
                        4,
                        row.remote_addr.to_ne_bytes().to_vec(),
                        port,
                    ));
                }
            }
        }
    }

    if let Some(buf) = fetch_table(|p, s| unsafe {
        GetExtendedTcpTable(p, s, 0, AF_INET6, TCP_TABLE_OWNER_PID_ALL, 0)
    }) && buf.len() >= 4
    {
        let count = u32::from_ne_bytes(buf[0..4].try_into().unwrap()) as usize;
        let row_sz = std::mem::size_of::<TcpRow6>();
        for i in 0..count {
            let off = 4 + i * row_sz;
            if off + row_sz > buf.len() {
                break;
            }
            let row = unsafe { std::ptr::read_unaligned(buf.as_ptr().add(off) as *const TcpRow6) };
            if let Some(sum) = out.get_mut(&row.owning_pid) {
                if row.state == MIB_TCP_STATE_LISTEN {
                    sum.tcp_listening += 1;
                } else if row.state == MIB_TCP_STATE_ESTAB && !is_loopback_v6(row.remote_addr) {
                    sum.tcp_established += 1;
                    let port = u16::from_be((row.remote_port & 0xffff) as u16);
                    endpoints.entry(row.owning_pid).or_default().insert((
                        6,
                        row.remote_addr.to_vec(),
                        port,
                    ));
                }
            }
        }
    }

    if let Some(buf) =
        fetch_table(|p, s| unsafe { GetExtendedUdpTable(p, s, 0, AF_INET, UDP_TABLE_OWNER_PID, 0) })
        && buf.len() >= 4
    {
        let count = u32::from_ne_bytes(buf[0..4].try_into().unwrap()) as usize;
        let row_sz = std::mem::size_of::<UdpRow4>();
        for i in 0..count {
            let off = 4 + i * row_sz;
            if off + row_sz > buf.len() {
                break;
            }
            let row = unsafe { std::ptr::read_unaligned(buf.as_ptr().add(off) as *const UdpRow4) };
            if let Some(sum) = out.get_mut(&row.owning_pid)
                && !is_loopback_v4(row.local_addr)
            {
                sum.udp_sockets += 1;
            }
        }
    }

    if let Some(buf) = fetch_table(|p, s| unsafe {
        GetExtendedUdpTable(p, s, 0, AF_INET6, UDP_TABLE_OWNER_PID, 0)
    }) && buf.len() >= 4
    {
        let count = u32::from_ne_bytes(buf[0..4].try_into().unwrap()) as usize;
        let row_sz = std::mem::size_of::<UdpRow6>();
        for i in 0..count {
            let off = 4 + i * row_sz;
            if off + row_sz > buf.len() {
                break;
            }
            let row = unsafe { std::ptr::read_unaligned(buf.as_ptr().add(off) as *const UdpRow6) };
            if let Some(sum) = out.get_mut(&row.owning_pid)
                && !is_loopback_v6(row.local_addr)
            {
                sum.udp_sockets += 1;
            }
        }
    }

    for (pid, eps) in endpoints {
        if let Some(sum) = out.get_mut(&pid) {
            sum.remote_endpoints = eps.len();
        }
    }
    Ok(out)
}

#[cfg(target_os = "linux")]
fn query_sockets_by_pid(pids: Vec<u32>) -> Result<BTreeMap<u32, ProcessSocketSummary>, ()> {
    use std::fs;
    let mut inode_to_pid: BTreeMap<u64, u32> = BTreeMap::new();
    let mut out: BTreeMap<u32, ProcessSocketSummary> = BTreeMap::new();
    for pid in pids {
        let fd_dir = format!("/proc/{pid}/fd");
        let Ok(entries) = fs::read_dir(fd_dir) else {
            continue;
        };
        out.insert(pid, ProcessSocketSummary::default());
        for entry in entries.flatten() {
            let Ok(target) = fs::read_link(entry.path()) else {
                continue;
            };
            let s = target.to_string_lossy();
            if let Some(inode) = s
                .strip_prefix("socket:[")
                .and_then(|v| v.strip_suffix(']'))
                .and_then(|v| v.parse::<u64>().ok())
            {
                inode_to_pid.insert(inode, pid);
            }
        }
    }
    for (path, is_tcp) in [
        ("/proc/net/tcp", true),
        ("/proc/net/tcp6", true),
        ("/proc/net/udp", false),
        ("/proc/net/udp6", false),
    ] {
        let Ok(content) = fs::read_to_string(path) else {
            continue;
        };
        for line in content.lines().skip(1) {
            let cols: Vec<&str> = line.split_whitespace().collect();
            if cols.len() < 10 {
                continue;
            }
            let Ok(inode) = cols[9].parse::<u64>() else {
                continue;
            };
            let Some(&pid) = inode_to_pid.get(&inode) else {
                continue;
            };
            let Some(sum) = out.get_mut(&pid) else {
                continue;
            };
            if is_tcp {
                match cols[3] {
                    "0A" => sum.tcp_listening += 1,
                    "01" => {
                        sum.tcp_established += 1;
                        sum.remote_endpoints += 1;
                    }
                    _ => {}
                }
            } else {
                sum.udp_sockets += 1;
            }
        }
    }
    Ok(out)
}

#[cfg(not(any(windows, target_os = "linux")))]
fn query_sockets_by_pid(_pids: Vec<u32>) -> Result<BTreeMap<u32, ProcessSocketSummary>, ()> {
    Err(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn disabled_correlation_queries_nothing_and_keeps_disclaimer() {
        let report = correlate_active(&[], false);
        assert!(!report.enabled);
        assert!(report.processes.is_empty());
        assert!(report.disclaimer.contains("does not prove"));
    }

    #[cfg(windows)]
    #[test]
    fn windows_socket_query_succeeds_for_self_pid() {
        let pid = std::process::id();
        let result = query_sockets_by_pid(vec![pid]);
        assert!(result.is_ok());
        assert!(result.unwrap().contains_key(&pid));
    }
}
