pub mod models;
pub mod server;

use std::{
    ffi::CStr,
    net::SocketAddr,
    os::raw::c_char,
    path::PathBuf,
    thread::JoinHandle,
    time::{SystemTime, UNIX_EPOCH},
};

use librqbit::{DhtSessionConfig, ListenerMode, ListenerOptions, Session, SessionOptions};
use parking_lot::Mutex;
use tokio::sync::oneshot;

use crate::server::{build_router, AppState};

struct RunningInstance {
    port: u16,
    state: AppState,
    thread: Option<JoinHandle<()>>,
    session_dir: PathBuf,
}

static INSTANCE: Mutex<Option<RunningInstance>> = Mutex::new(None);

fn start_inner(port: u16, data_dir: PathBuf, _cache_bytes: u64) -> i32 {
    let mut guard = INSTANCE.lock();
    if let Some(existing) = guard.as_ref() {
        return existing.port as i32;
    }

    let ts = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0);
    let session_dir = data_dir.join(format!("rqbit_session_{}_{}", std::process::id(), ts));
    if std::fs::create_dir_all(&session_dir).is_err() {
        return -1;
    }

    let (ready_tx, ready_rx) = std::sync::mpsc::sync_channel::<Result<(u16, AppState), i32>>(1);
    let session_dir_thread = session_dir.clone();

    let thread = match std::thread::Builder::new()
        .name("weebverse-torrent".to_string())
        .spawn(move || {
            let rt = match tokio::runtime::Builder::new_multi_thread()
                .worker_threads(2)
                .enable_all()
                .build()
            {
                Ok(rt) => rt,
                Err(_) => {
                    let _ = ready_tx.send(Err(-3));
                    return;
                }
            };

            rt.block_on(async move {
                let mut opts = SessionOptions {
                    dht: Some(DhtSessionConfig {
                        persistence: None,
                        ..Default::default()
                    }),
                    persistence: None,
                    fastresume: false,
                    disable_trackers: false,
                    listen: Some(ListenerOptions {
                        mode: ListenerMode::TcpAndUtp,
                        listen_addr: SocketAddr::from(([0, 0, 0, 0], 0)),
                        enable_upnp_port_forwarding: false,
                        ..Default::default()
                    }),
                    ..Default::default()
                };
                opts.concurrent_init_limit = Some(4);

                let session = match Session::new_with_opts(session_dir_thread.clone(), opts).await
                {
                    Ok(s) => s,
                    Err(_) => {
                        let _ = ready_tx.send(Err(-4));
                        return;
                    }
                };

                let listener = match tokio::net::TcpListener::bind(("127.0.0.1", port)).await {
                    Ok(l) => l,
                    Err(_) => {
                        session.stop().await;
                        let _ = ready_tx.send(Err(-2));
                        return;
                    }
                };

                let bound_port = match listener.local_addr() {
                    Ok(addr) => addr.port(),
                    Err(_) => {
                        session.stop().await;
                        let _ = ready_tx.send(Err(-2));
                        return;
                    }
                };

                let (shutdown_tx, shutdown_rx) = oneshot::channel::<()>();
                let app_state = AppState::new(session.clone(), shutdown_tx);
                let router = build_router(app_state.clone());

                if ready_tx.send(Ok((bound_port, app_state.clone()))).is_err() {
                    session.stop().await;
                    return;
                }

                let _ = axum::serve(listener, router)
                    .with_graceful_shutdown(async move {
                        let _ = shutdown_rx.await;
                    })
                    .await;

                // Ensure all torrents are deleted cleanly before stopping session.
                let hashes: Vec<String> = app_state.entries.read().keys().cloned().collect();
                for hash in hashes {
                    let _ = server::remove_torrent_inner(&app_state, &hash).await;
                }
                session.stop().await;
            });
        }) {
        Ok(h) => h,
        Err(_) => {
            let _ = std::fs::remove_dir_all(&session_dir);
            return -3;
        }
    };

    match ready_rx.recv() {
        Ok(Ok((bound_port, state))) => {
            *guard = Some(RunningInstance {
                port: bound_port,
                state,
                thread: Some(thread),
                session_dir,
            });
            bound_port as i32
        }
        Ok(Err(code)) => {
            let _ = thread.join();
            let _ = std::fs::remove_dir_all(&session_dir);
            code
        }
        Err(_) => {
            let _ = thread.join();
            let _ = std::fs::remove_dir_all(&session_dir);
            -5
        }
    }
}

fn stop_inner() {
    let instance_opt = INSTANCE.lock().take();
    if let Some(mut instance) = instance_opt {
        instance.state.trigger_shutdown();
        if let Some(thread) = instance.thread.take() {
            let _ = thread.join();
        }
        let _ = std::fs::remove_dir_all(&instance.session_dir);
    }
}

/// Starts the embedded Rust torrent HTTP streaming server.
/// Returns the bound localhost TCP port (`> 0`) on success, or negative error code on failure.
#[no_mangle]
pub extern "C" fn weebverse_torrent_start(
    port: u16,
    data_dir: *const c_char,
    cache_bytes: u64,
) -> i32 {
    std::panic::catch_unwind(|| {
        let dir_path = if data_dir.is_null() {
            std::env::temp_dir()
        } else {
            let cstr = unsafe { CStr::from_ptr(data_dir) };
            match cstr.to_str() {
                Ok(s) if !s.trim().is_empty() => PathBuf::from(s),
                _ => std::env::temp_dir(),
            }
        };
        start_inner(port, dir_path, cache_bytes)
    })
    .unwrap_or(-99)
}

/// Stops the embedded Rust torrent server and cleans up all temporary torrent storage.
#[no_mangle]
pub extern "C" fn weebverse_torrent_stop() {
    let _ = std::panic::catch_unwind(stop_inner);
}

/// Returns `1` if the embedded torrent server is currently running, `0` otherwise.
#[no_mangle]
pub extern "C" fn weebverse_torrent_is_running() -> i32 {
    std::panic::catch_unwind(|| {
        if INSTANCE.lock().is_some() {
            1
        } else {
            0
        }
    })
    .unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::parse_byte_range;
    use std::ffi::CString;
    use std::io::{Read, Write};
    use std::net::TcpStream;

    fn http_request(port: u16, req: &str) -> (u16, String, String) {
        let mut stream = TcpStream::connect(("127.0.0.1", port)).expect("connect localhost");
        stream
            .set_read_timeout(Some(std::time::Duration::from_secs(5)))
            .unwrap();
        stream.write_all(req.as_bytes()).unwrap();
        stream.flush().unwrap();
        let mut resp = String::new();
        let _ = stream.read_to_string(&mut resp);
        let (head, body) = resp.split_once("\r\n\r\n").unwrap_or((&resp, ""));
        let status = head
            .lines()
            .next()
            .and_then(|l| l.split_whitespace().nth(1))
            .and_then(|s| s.parse::<u16>().ok())
            .unwrap_or(0);
        (status, head.to_string(), body.to_string())
    }

    fn make_minimal_torrent(file_name: &str, content: &[u8]) -> Vec<u8> {
        use std::fmt::Write as _;
        // Compute 20-byte SHA-1 piece hash of single piece using ring or dummy fixed 20 bytes
        // Note: librqbit parses info dict; piece hash doesn't need real data until streaming.
        let piece_hash = [0x42_u8; 20];
        let mut info = Vec::new();
        info.extend_from_slice(b"d6:length");
        let mut s = String::new();
        let _ = write!(&mut s, "i{}e", content.len());
        info.extend_from_slice(s.as_bytes());
        info.extend_from_slice(b"4:name");
        info.extend_from_slice(format!("{}:{}", file_name.len(), file_name).as_bytes());
        info.extend_from_slice(b"12:piece lengthi16384e6:pieces20:");
        info.extend_from_slice(&piece_hash);
        info.push(b'e');

        let mut root = Vec::new();
        root.extend_from_slice(b"d4:info");
        root.extend_from_slice(&info);
        root.push(b'e');
        root
    }

    #[test]
    fn range_parser_handles_valid_and_invalid_ranges() {
        assert_eq!(parse_byte_range(None, 100), Ok(None));
        assert_eq!(parse_byte_range(Some("bytes=0-15"), 100), Ok(Some((0, 16))));
        assert_eq!(parse_byte_range(Some("bytes=10-"), 100), Ok(Some((10, 100))));
        assert_eq!(parse_byte_range(Some("bytes=-20"), 100), Ok(Some((80, 100))));
        assert_eq!(parse_byte_range(Some("bytes=50-500"), 100), Ok(Some((50, 100))));
        assert_eq!(parse_byte_range(Some("bytes=100-"), 100), Err(()));
        assert_eq!(parse_byte_range(Some("bytes=50-10"), 100), Err(()));
        assert_eq!(parse_byte_range(Some("bytes=0-0"), 0), Err(()));
        assert_eq!(parse_byte_range(Some("items=0-5"), 100), Err(()));
    }

    #[test]
    fn ffi_lifecycle_and_torrserver_rest_endpoints() {
        let tmp = std::env::temp_dir().join(format!("weebverse_rust_test_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&tmp);
        std::fs::create_dir_all(&tmp).unwrap();
        let c_dir = CString::new(tmp.to_string_lossy().as_bytes()).unwrap();

        assert_eq!(weebverse_torrent_is_running(), 0);
        let port = weebverse_torrent_start(0, c_dir.as_ptr(), 64 * 1024 * 1024);
        assert!(port > 0, "expected valid port, got {port}");
        assert_eq!(weebverse_torrent_is_running(), 1);
        let p = port as u16;

        // 1. /echo
        let (st, _, body) = http_request(
            p,
            &format!("GET /echo HTTP/1.1\r\nHost: 127.0.0.1:{p}\r\nConnection: close\r\n\r\n"),
        );
        assert_eq!(st, 200);
        assert!(body.contains("WeebVerse"));

        // 2. /settings get & set & def
        let set_body = r#"{"action":"set","sets":{"ConnectionsLimit":50}}"#;
        let (st, _, body) = http_request(
            p,
            &format!(
                "POST /settings HTTP/1.1\r\nHost: 127.0.0.1:{p}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{set_body}",
                set_body.len()
            ),
        );
        assert_eq!(st, 200);
        let parsed: serde_json::Value = serde_json::from_str(&body).unwrap();
        assert_eq!(parsed["ConnectionsLimit"], 50);

        // 3. /torrent/upload synthetic .torrent
        let torrent_bytes = make_minimal_torrent("Episode 01.mkv", b"hello-mkv-payload");
        let boundary = "----WeebVerseTestBoundary";
        let mut mp = Vec::new();
        mp.extend_from_slice(
            format!(
                "--{boundary}\r\nContent-Disposition: form-data; name=\"title\"\r\n\r\nTest Anime\r\n"
            )
            .as_bytes(),
        );
        mp.extend_from_slice(
            format!(
                "--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"test.torrent\"\r\nContent-Type: application/x-bittorrent\r\n\r\n"
            )
            .as_bytes(),
        );
        mp.extend_from_slice(&torrent_bytes);
        mp.extend_from_slice(format!("\r\n--{boundary}--\r\n").as_bytes());

        let mut stream = TcpStream::connect(("127.0.0.1", p)).unwrap();
        let req_head = format!(
            "POST /torrent/upload HTTP/1.1\r\nHost: 127.0.0.1:{p}\r\nContent-Type: multipart/form-data; boundary={boundary}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
            mp.len()
        );
        stream.write_all(req_head.as_bytes()).unwrap();
        stream.write_all(&mp).unwrap();
        let mut resp = String::new();
        let _ = stream.read_to_string(&mut resp);
        let (_, body) = resp.split_once("\r\n\r\n").unwrap();
        let added: serde_json::Value = serde_json::from_str(body).unwrap();
        let hash = added["hash"].as_str().unwrap().to_string();
        assert_eq!(added["file_stats"][0]["id"], 1);
        assert_eq!(added["file_stats"][0]["path"], "Episode 01.mkv");

        // 4. /torrents get & list & rem
        let get_body = format!(r#"{{"action":"get","hash":"{hash}"}}"#);
        let (st, _, body) = http_request(
            p,
            &format!(
                "POST /torrents HTTP/1.1\r\nHost: 127.0.0.1:{p}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{get_body}",
                get_body.len()
            ),
        );
        assert_eq!(st, 200);
        let got: serde_json::Value = serde_json::from_str(&body).unwrap();
        assert_eq!(got["hash"], hash);

        let rem_body = format!(r#"{{"action":"rem","hash":"{hash}"}}"#);
        let (st, _, _) = http_request(
            p,
            &format!(
                "POST /torrents HTTP/1.1\r\nHost: 127.0.0.1:{p}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{rem_body}",
                rem_body.len()
            ),
        );
        assert_eq!(st, 200);

        // 5. Stop cleans up server & session directory
        weebverse_torrent_stop();
        assert_eq!(weebverse_torrent_is_running(), 0);
        let remaining: Vec<_> = std::fs::read_dir(&tmp).unwrap().collect();
        assert!(remaining.is_empty(), "session dir was not removed on stop");
        let _ = std::fs::remove_dir_all(&tmp);
    }
}
