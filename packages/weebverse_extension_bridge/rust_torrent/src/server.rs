use std::{
    collections::{HashMap, HashSet},
    io::SeekFrom,
    sync::Arc,
    time::{SystemTime, UNIX_EPOCH},
};

use axum::{
    body::Body,
    extract::{DefaultBodyLimit, Multipart, Path, Query, State},
    http::{HeaderMap, HeaderValue, Method, StatusCode},
    response::{IntoResponse, Response},
    routing::{get, post},
    Json, Router,
};
use bytes::Bytes;
use librqbit::{
    api::TorrentIdOrHash,
    dht::Id20,
    AddTorrent, AddTorrentOptions, AddTorrentResponse, ManagedTorrent, Session, TorrentStatsState,
};

pub type ManagedTorrentHandle = Arc<ManagedTorrent>;
use parking_lot::{Mutex, RwLock};
use serde::Deserialize;
use serde_json::{json, Map, Value};
use tokio::{
    io::{AsyncReadExt, AsyncSeekExt},
    sync::oneshot,
    task::JoinHandle,
};
use tokio_util::io::ReaderStream;

use crate::models::{
    default_settings_json, guess_mime_type, merge_settings, normalize_magnet_or_link,
    parse_byte_range, parse_hex_hash_from_link, TorrentFileStatJson, TorrentInfoJson,
};

pub struct TrackedTorrent {
    pub hash: String,
    pub title: String,
    pub category: String,
    pub poster: String,
    pub data: String,
    pub timestamp: i64,
    pub handle: Option<ManagedTorrentHandle>,
    pub resolve_task: Option<JoinHandle<()>>,
    pub last_error: Option<String>,
}

#[derive(Clone)]
pub struct AppState {
    pub session: Arc<Session>,
    pub entries: Arc<RwLock<HashMap<String, TrackedTorrent>>>,
    pub settings: Arc<RwLock<Value>>,
    pub shutdown_tx: Arc<Mutex<Option<oneshot::Sender<()>>>>,
}

impl AppState {
    pub fn new(session: Arc<Session>, shutdown_tx: oneshot::Sender<()>) -> Self {
        Self {
            session,
            entries: Arc::new(RwLock::new(HashMap::new())),
            settings: Arc::new(RwLock::new(default_settings_json())),
            shutdown_tx: Arc::new(Mutex::new(Some(shutdown_tx))),
        }
    }

    pub fn trigger_shutdown(&self) {
        if let Some(tx) = self.shutdown_tx.lock().take() {
            let _ = tx.send(());
        }
    }
}

pub fn build_router(state: AppState) -> Router {
    Router::new()
        .route("/echo", get(h_echo))
        .route("/shutdown", get(h_shutdown))
        .route("/settings", post(h_settings))
        .route("/torrents", post(h_torrents))
        .route(
            "/torrent/upload",
            post(h_upload).layer(DefaultBodyLimit::max(32 * 1024 * 1024)),
        )
        .route("/stream", get(h_stream).head(h_stream))
        .route("/stream/{*filename}", get(h_stream).head(h_stream))
        .with_state(state)
}

fn now_epoch_secs() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

fn build_torrent_info(entry: &TrackedTorrent) -> TorrentInfoJson {
    let mut name = String::new();
    let mut torrent_size = 0_u64;
    let mut loaded_size = 0_u64;
    let mut download_speed = 0.0_f64;
    let mut upload_speed = 0.0_f64;
    let mut total_peers = 0_i32;
    let mut pending_peers = 0_i32;
    let mut active_peers = 0_i32;
    let mut connected_seeders = 0_i32;
    let mut half_open_peers = 0_i32;
    let mut stat = 1_i32; // gettingInfo by default while resolving
    let mut stat_string = String::from("getting info");
    let mut file_stats = Vec::new();
    let mut uploaded_bytes = 0_u64;

    if let Some(handle) = &entry.handle {
        if let Ok(meta_info) = handle.with_metadata(|meta| {
            let t_name = meta
                .info
                .name()
                .map(|s| s.to_string())
                .unwrap_or_default();
            let files: Vec<TorrentFileStatJson> = meta
                .file_infos
                .iter()
                .enumerate()
                .map(|(idx, fi)| TorrentFileStatJson {
                    id: idx + 1,
                    path: fi.relative_filename.to_string_lossy().replace('\\', "/"),
                    length: fi.len,
                })
                .collect();
            (t_name, meta.info.lengths().total_length(), files)
        }) {
            name = meta_info.0;
            torrent_size = meta_info.1;
            file_stats = meta_info.2;
        }

        let stats = handle.stats();
        if stats.total_bytes > 0 {
            torrent_size = stats.total_bytes;
        }
        loaded_size = stats.progress_bytes;
        uploaded_bytes = stats.uploaded_bytes;

        match stats.state {
            TorrentStatsState::Initializing { .. } => {
                stat = 1;
                stat_string = "getting info".to_string();
            }
            TorrentStatsState::Live => {
                stat = if file_stats.is_empty() { 1 } else { 3 };
                stat_string = if file_stats.is_empty() {
                    "getting info".to_string()
                } else {
                    "working".to_string()
                };
            }
            TorrentStatsState::Paused => {
                stat = 4;
                stat_string = "closed".to_string();
            }
            TorrentStatsState::Error => {
                stat = -1;
                stat_string = stats.error.unwrap_or_else(|| "error".to_string());
            }
        }

        if let Some(live) = stats.live {
            download_speed = live.download_speed.as_bytes() as f64;
            upload_speed = live.upload_speed.as_bytes() as f64;
            let ps = live.snapshot.peer_stats;
            active_peers = ps.live as i32;
            connected_seeders = ps.live_seeders as i32;
            pending_peers = ps.queued as i32;
            half_open_peers = ps.connecting as i32;
            total_peers = (ps.live + ps.queued + ps.connecting + ps.seen) as i32;
        }
    } else if let Some(err) = &entry.last_error {
        stat = -1;
        stat_string = err.clone();
    }

    let title = if !entry.title.is_empty() {
        entry.title.clone()
    } else if !name.is_empty() {
        name.clone()
    } else {
        entry.hash.clone()
    };

    TorrentInfoJson {
        title,
        category: entry.category.clone(),
        poster: entry.poster.clone(),
        data: entry.data.clone(),
        timestamp: entry.timestamp,
        name,
        hash: entry.hash.clone(),
        torrs_hash: entry.hash.clone(),
        stat,
        stat_string,
        loaded_size,
        torrent_size,
        preloaded_bytes: loaded_size,
        preload_size: 0,
        download_speed,
        upload_speed,
        total_peers,
        pending_peers,
        active_peers,
        connected_seeders,
        half_open_peers,
        bytes_written: loaded_size,
        bytes_written_data: loaded_size,
        bytes_read: uploaded_bytes,
        bytes_read_data: uploaded_bytes,
        bytes_read_useful_data: uploaded_bytes,
        chunks_written: 0,
        chunks_read: 0,
        chunks_read_useful: 0,
        chunks_read_wasted: 0,
        pieces_dirtied_good: 0,
        pieces_dirtied_bad: 0,
        duration_seconds: 0.0,
        bit_rate: String::new(),
        file_stats,
    }
}

async fn h_echo() -> &'static str {
    "WeebVerse-RustTorrent 1.0"
}

async fn h_shutdown(State(state): State<AppState>) -> StatusCode {
    let state_clone = state.clone();
    tokio::spawn(async move {
        let hashes: Vec<String> = state_clone.entries.read().keys().cloned().collect();
        for hash in hashes {
            let _ = remove_torrent_inner(&state_clone, &hash).await;
        }
        state_clone.trigger_shutdown();
    });
    StatusCode::OK
}

#[derive(Deserialize)]
struct SettingsActionReq {
    action: String,
    sets: Option<Map<String, Value>>,
}

async fn h_settings(
    State(state): State<AppState>,
    Json(req): Json<SettingsActionReq>,
) -> Response {
    match req.action.as_str() {
        "get" => {
            let snapshot = state.settings.read().clone();
            Json(snapshot).into_response()
        }
        "set" => {
            let mut guard = state.settings.write();
            if let Some(updates) = req.sets {
                merge_settings(&mut guard, &updates);
            }
            Json(guard.clone()).into_response()
        }
        "def" => {
            let mut guard = state.settings.write();
            *guard = default_settings_json();
            Json(guard.clone()).into_response()
        }
        other => (
            StatusCode::BAD_REQUEST,
            format!("Unsupported settings action: {other}"),
        )
            .into_response(),
    }
}

#[derive(Deserialize)]
struct TorrentsActionReq {
    action: String,
    link: Option<String>,
    hash: Option<String>,
    title: Option<String>,
    category: Option<String>,
    poster: Option<String>,
    data: Option<String>,
    #[allow(dead_code)]
    save_to_db: Option<bool>,
}

async fn h_torrents(
    State(state): State<AppState>,
    Json(req): Json<TorrentsActionReq>,
) -> Response {
    match req.action.as_str() {
        "add" => {
            let Some(raw_link) = req.link else {
                return (StatusCode::BAD_REQUEST, "Missing link").into_response();
            };
            let normalized = normalize_magnet_or_link(&raw_link);
            let Some(hash) = parse_hex_hash_from_link(&normalized) else {
                return (StatusCode::BAD_REQUEST, "Invalid magnet link or infohash")
                    .into_response();
            };

            let title = req.title.unwrap_or_default();
            let category = req.category.unwrap_or_default();
            let poster = req.poster.unwrap_or_default();
            let data = req.data.unwrap_or_default();

            // Check if already tracked
            {
                let mut entries = state.entries.write();
                if let Some(existing) = entries.get_mut(&hash) {
                    if !title.is_empty() {
                        existing.title = title;
                    }
                    if !category.is_empty() {
                        existing.category = category;
                    }
                    if !poster.is_empty() {
                        existing.poster = poster;
                    }
                    if !data.is_empty() {
                        existing.data = data;
                    }
                    return Json(build_torrent_info(existing)).into_response();
                }

                let mut tracked = TrackedTorrent {
                    hash: hash.clone(),
                    title,
                    category,
                    poster,
                    data,
                    timestamp: now_epoch_secs(),
                    handle: None,
                    resolve_task: None,
                    last_error: None,
                };

                let state_bg = state.clone();
                let hash_bg = hash.clone();
                let url_bg = normalized;
                let join_handle = tokio::spawn(async move {
                    let opts = AddTorrentOptions {
                        overwrite: true,
                        only_files: Some(Vec::new()),
                        ..Default::default()
                    };
                    match state_bg
                        .session
                        .add_torrent(AddTorrent::from_url(&url_bg), Some(opts))
                        .await
                    {
                        Ok(resp) => {
                            let handle_opt = match resp {
                                AddTorrentResponse::Added(_, h)
                                | AddTorrentResponse::AlreadyManaged(_, h) => Some(h),
                                AddTorrentResponse::ListOnly(_) => None,
                            };
                            let orphan_id = {
                                let mut map = state_bg.entries.write();
                                if let Some(entry) = map.get_mut(&hash_bg) {
                                    entry.handle = handle_opt;
                                    entry.resolve_task = None;
                                    None
                                } else {
                                    handle_opt.map(|h| h.id())
                                }
                            };
                            if let Some(id) = orphan_id {
                                // Entry was removed before add finished; delete orphan immediately.
                                let _ = state_bg
                                    .session
                                    .delete(TorrentIdOrHash::Id(id), true)
                                    .await;
                            }
                        }
                        Err(e) => {
                            let mut map = state_bg.entries.write();
                            if let Some(entry) = map.get_mut(&hash_bg) {
                                entry.last_error = Some(format!("{e:#}"));
                                entry.resolve_task = None;
                            }
                        }
                    }
                });

                tracked.resolve_task = Some(join_handle);
                let info = build_torrent_info(&tracked);
                entries.insert(hash, tracked);
                Json(info).into_response()
            }
        }
        "list" => {
            let entries = state.entries.read();
            let list: Vec<TorrentInfoJson> = entries.values().map(build_torrent_info).collect();
            Json(list).into_response()
        }
        "get" => {
            let Some(hash) = req.hash.map(|h| h.trim().to_ascii_lowercase()) else {
                return (StatusCode::BAD_REQUEST, "Missing hash").into_response();
            };
            let entries = state.entries.read();
            if let Some(entry) = entries.get(&hash) {
                Json(build_torrent_info(entry)).into_response()
            } else {
                (StatusCode::NOT_FOUND, format!("Torrent {hash} not found")).into_response()
            }
        }
        "rem" => {
            let Some(hash) = req.hash.map(|h| h.trim().to_ascii_lowercase()) else {
                return (StatusCode::BAD_REQUEST, "Missing hash").into_response();
            };
            let _ = remove_torrent_inner(&state, &hash).await;
            Json(json!({"status": "ok"})).into_response()
        }
        "drop" => {
            let Some(hash) = req.hash.map(|h| h.trim().to_ascii_lowercase()) else {
                return (StatusCode::BAD_REQUEST, "Missing hash").into_response();
            };
            let handle_opt = state
                .entries
                .read()
                .get(&hash)
                .and_then(|e| e.handle.clone());
            if let Some(handle) = handle_opt {
                let _ = state.session.pause(&handle).await;
            }
            Json(json!({"status": "ok"})).into_response()
        }
        "set" => {
            let Some(hash) = req.hash.map(|h| h.trim().to_ascii_lowercase()) else {
                return (StatusCode::BAD_REQUEST, "Missing hash").into_response();
            };
            let mut entries = state.entries.write();
            if let Some(entry) = entries.get_mut(&hash) {
                if let Some(t) = req.title {
                    entry.title = t;
                }
                if let Some(p) = req.poster {
                    entry.poster = p;
                }
                if let Some(c) = req.category {
                    entry.category = c;
                }
                if let Some(d) = req.data {
                    entry.data = d;
                }
                Json(build_torrent_info(entry)).into_response()
            } else {
                (StatusCode::NOT_FOUND, format!("Torrent {hash} not found")).into_response()
            }
        }
        other => (
            StatusCode::BAD_REQUEST,
            format!("Unsupported torrents action: {other}"),
        )
            .into_response(),
    }
}

pub async fn remove_torrent_inner(state: &AppState, hash: &str) -> anyhow::Result<()> {
    let removed = state.entries.write().remove(hash);
    if let Some(mut entry) = removed {
        if let Some(task) = entry.resolve_task.take() {
            task.abort();
        }
        if let Some(handle) = entry.handle {
            let id = handle.id();
            let _ = state.session.delete(TorrentIdOrHash::Id(id), true).await;
        }
    } else if let Ok(id20) = hash.parse::<Id20>() {
        let _ = state.session.delete(TorrentIdOrHash::Hash(id20), true).await;
    }
    Ok(())
}

async fn h_upload(State(state): State<AppState>, mut multipart: Multipart) -> Response {
    let mut torrent_bytes: Option<Bytes> = None;
    let mut title = String::new();
    let mut category = String::new();
    let mut poster = String::new();
    let mut data = String::new();

    while let Ok(Some(field)) = multipart.next_field().await {
        let name = field.name().unwrap_or_default().to_string();
        match name.as_str() {
            "file" => {
                if let Ok(b) = field.bytes().await {
                    torrent_bytes = Some(b);
                }
            }
            "title" => {
                if let Ok(t) = field.text().await {
                    title = t;
                }
            }
            "category" => {
                if let Ok(t) = field.text().await {
                    category = t;
                }
            }
            "poster" => {
                if let Ok(t) = field.text().await {
                    poster = t;
                }
            }
            "data" => {
                if let Ok(t) = field.text().await {
                    data = t;
                }
            }
            _ => {}
        }
    }

    let Some(bytes) = torrent_bytes else {
        return (StatusCode::BAD_REQUEST, "Missing file field").into_response();
    };

    let opts = AddTorrentOptions {
        overwrite: true,
        only_files: Some(Vec::new()),
        ..Default::default()
    };

    match state
        .session
        .add_torrent(AddTorrent::from_bytes(bytes), Some(opts))
        .await
    {
        Ok(resp) => {
            let Some(handle) = resp.into_handle() else {
                return (
                    StatusCode::INTERNAL_SERVER_ERROR,
                    "Unexpected list-only response",
                )
                    .into_response();
            };
            let hash = handle.info_hash().as_string();
            let mut entries = state.entries.write();
            let entry = TrackedTorrent {
                hash: hash.clone(),
                title,
                category,
                poster,
                data,
                timestamp: now_epoch_secs(),
                handle: Some(handle),
                resolve_task: None,
                last_error: None,
            };
            let info = build_torrent_info(&entry);
            entries.insert(hash, entry);
            Json(info).into_response()
        }
        Err(e) => (
            StatusCode::BAD_REQUEST,
            format!("Failed to add torrent file: {e:#}"),
        )
            .into_response(),
    }
}

#[derive(Deserialize)]
struct StreamQuery {
    link: String,
    #[serde(default = "default_stream_index")]
    index: usize,
    preload: Option<String>,
}

fn default_stream_index() -> usize {
    1
}

async fn h_stream(
    method: Method,
    State(state): State<AppState>,
    filename_opt: Option<Path<String>>,
    Query(query): Query<StreamQuery>,
    headers: HeaderMap,
) -> Response {
    let hash = query.link.trim().to_ascii_lowercase();
    let hash = parse_hex_hash_from_link(&hash).unwrap_or(hash);

    let handle_opt = state
        .entries
        .read()
        .get(&hash)
        .and_then(|e| e.handle.clone());
    let Some(handle) = handle_opt else {
        return (
            StatusCode::NOT_FOUND,
            "Torrent not ready or unknown infohash",
        )
            .into_response();
    };

    let file_idx = query.index.saturating_sub(1);

    // Ensure the requested file is included in only_files and the torrent is active.
    let mut need_only_files_update = true;
    if let Some(current_files) = handle.only_files() {
        if current_files == vec![file_idx] {
            need_only_files_update = false;
        }
    }
    if need_only_files_update {
        let mut set = HashSet::new();
        set.insert(file_idx);
        if let Err(e) = state.session.update_only_files(&handle, &set).await {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                format!("Failed selecting file {file_idx}: {e:#}"),
            )
                .into_response();
        }
    }
    if matches!(handle.stats().state, TorrentStatsState::Paused) {
        let _ = state.session.unpause(&handle).await;
    }

    // Handle TorrServer-compatible `?preload=` trigger without blocking.
    if query.preload.is_some() {
        let h_clone = handle.clone();
        tokio::spawn(async move {
            if let Ok(mut s) = h_clone.stream(file_idx).await {
                let len = s.len();
                let mut buf = [0_u8; 64 * 1024];
                let _ = s.read(&mut buf).await;
                if len > 256 * 1024 {
                    if s.seek(SeekFrom::Start(len - 256 * 1024)).await.is_ok() {
                        let _ = s.read(&mut buf).await;
                    }
                }
            }
        });
        return StatusCode::OK.into_response();
    }

    let file_name = filename_opt.map(|p| p.0).or_else(|| {
        handle
            .with_metadata(|meta| {
                meta.file_infos
                    .get(file_idx)
                    .map(|f| f.relative_filename.to_string_lossy().to_string())
            })
            .ok()
            .flatten()
    });

    let mut stream = match handle.stream(file_idx).await {
        Ok(s) => s,
        Err(e) => {
            return (
                StatusCode::NOT_FOUND,
                format!("Unable to open stream for file {file_idx}: {e:#}"),
            )
                .into_response();
        }
    };

    let total_len = stream.len();
    let range_header = headers.get(http::header::RANGE).and_then(|v| v.to_str().ok());
    let parsed_range = match parse_byte_range(range_header, total_len) {
        Ok(r) => r,
        Err(()) => {
            let mut err_headers = HeaderMap::new();
            if let Ok(v) = HeaderValue::from_str(&format!("bytes */{total_len}")) {
                err_headers.insert(http::header::CONTENT_RANGE, v);
            }
            return (StatusCode::RANGE_NOT_SATISFIABLE, err_headers).into_response();
        }
    };

    let mut out_headers = HeaderMap::new();
    out_headers.insert(
        http::header::ACCEPT_RANGES,
        HeaderValue::from_static("bytes"),
    );
    let mime = file_name
        .as_deref()
        .map(guess_mime_type)
        .unwrap_or("application/octet-stream");
    out_headers.insert(http::header::CONTENT_TYPE, HeaderValue::from_static(mime));

    let (status, start, length) = match parsed_range {
        Some((start, end_excl)) => {
            let len = end_excl.saturating_sub(start);
            if let Ok(v) = HeaderValue::from_str(&format!(
                "bytes {}-{}/{}",
                start,
                end_excl.saturating_sub(1),
                total_len
            )) {
                out_headers.insert(http::header::CONTENT_RANGE, v);
            }
            (StatusCode::PARTIAL_CONTENT, start, len)
        }
        None => (StatusCode::OK, 0, total_len),
    };

    if let Ok(v) = HeaderValue::from_str(&length.to_string()) {
        out_headers.insert(http::header::CONTENT_LENGTH, v);
    }

    if method == Method::HEAD {
        return (status, out_headers, Body::empty()).into_response();
    }

    if start > 0 {
        if let Err(e) = stream.seek(SeekFrom::Start(start)).await {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                format!("Failed seeking stream to {start}: {e:#}"),
            )
                .into_response();
        }
    }

    let reader_stream = ReaderStream::with_capacity(stream.take(length), 64 * 1024);
    (status, out_headers, Body::from_stream(reader_stream)).into_response()
}
