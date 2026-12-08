use serde::{Deserialize, Serialize};
use serde_json::{json, Map, Value};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TorrentFileStatJson {
    pub id: usize,
    pub path: String,
    pub length: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TorrentInfoJson {
    pub title: String,
    pub category: String,
    pub poster: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub data: String,
    pub timestamp: i64,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub name: String,
    pub hash: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub torrs_hash: String,
    pub stat: i32,
    pub stat_string: String,
    pub loaded_size: u64,
    pub torrent_size: u64,
    pub preloaded_bytes: u64,
    pub preload_size: u64,
    pub download_speed: f64,
    pub upload_speed: f64,
    pub total_peers: i32,
    pub pending_peers: i32,
    pub active_peers: i32,
    pub connected_seeders: i32,
    pub half_open_peers: i32,
    pub bytes_written: u64,
    pub bytes_written_data: u64,
    pub bytes_read: u64,
    pub bytes_read_data: u64,
    pub bytes_read_useful_data: u64,
    pub chunks_written: u64,
    pub chunks_read: u64,
    pub chunks_read_useful: u64,
    pub chunks_read_wasted: u64,
    pub pieces_dirtied_good: u64,
    pub pieces_dirtied_bad: u64,
    pub duration_seconds: f64,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub bit_rate: String,
    pub file_stats: Vec<TorrentFileStatJson>,
}

/// Default TorrServer-compatible BTSets JSON object.
pub fn default_settings_json() -> Value {
    json!({
        "CacheSize": 64 * 1024 * 1024_i64,
        "ReaderReadAHead": 95,
        "PreloadCache": 50,
        "UseDisk": false,
        "TorrentsSavePath": "",
        "RemoveCacheOnDrop": false,
        "ForceEncrypt": false,
        "RetrackersMode": 1,
        "TorrentDisconnectTimeout": 30,
        "EnableDebug": false,
        "EnableDLNA": false,
        "EnableBonjour": true,
        "FriendlyName": "",
        "EnableRutorSearch": false,
        "EnableTorznabSearch": false,
        "TorznabUrls": [],
        "TMDBSettings": {
            "APIKey": "",
            "APIURL": "https://api.themoviedb.org",
            "ImageURL": "https://image.tmdb.org",
            "ImageURLRu": "https://imagetmdb.com"
        },
        "EnableIPv6": false,
        "DisableTCP": false,
        "DisableUTP": false,
        "DisableUPNP": false,
        "DisableDHT": false,
        "DisablePEX": false,
        "DisableUpload": false,
        "DownloadRateLimit": 0,
        "UploadRateLimit": 0,
        "ConnectionsLimit": 25,
        "PeersListenPort": 0,
        "EnableLPD": true,
        "LPDIPv6": false,
        "SslPort": 0,
        "SslCert": "",
        "SslKey": "",
        "ResponsiveMode": true,
        "ShowFSActiveTorr": true,
        "StoreSettingsInJson": true,
        "StoreViewedInJson": false,
        "TrackTimecode": false
    })
}

pub fn merge_settings(current: &mut Value, updates: &Map<String, Value>) {
    if let Some(obj) = current.as_object_mut() {
        for (k, v) in updates {
            obj.insert(k.clone(), v.clone());
        }
    }
}

pub fn parse_hex_hash_from_link(link: &str) -> Option<String> {
    let trimmed = link.trim();
    if trimmed.len() == 40 && trimmed.chars().all(|c| c.is_ascii_hexdigit()) {
        return Some(trimmed.to_ascii_lowercase());
    }
    if let Ok(magnet) = librqbit::Magnet::parse(trimmed) {
        if let Some(id20) = magnet.as_id20() {
            return Some(id20.as_string());
        }
    }
    None
}

pub fn normalize_magnet_or_link(link: &str) -> String {
    let trimmed = link.trim();
    if trimmed.len() == 40 && trimmed.chars().all(|c| c.is_ascii_hexdigit()) {
        format!("magnet:?xt=urn:btih:{}", trimmed.to_ascii_lowercase())
    } else {
        trimmed.to_string()
    }
}

pub fn guess_mime_type(name: &str) -> &'static str {
    let lower = name.to_ascii_lowercase();
    if lower.ends_with(".mkv") {
        "video/x-matroska"
    } else if lower.ends_with(".mp4") || lower.ends_with(".m4v") {
        "video/mp4"
    } else if lower.ends_with(".webm") {
        "video/webm"
    } else if lower.ends_with(".avi") {
        "video/x-msvideo"
    } else if lower.ends_with(".mov") {
        "video/quicktime"
    } else if lower.ends_with(".ts") {
        "video/mp2t"
    } else if lower.ends_with(".mp3") {
        "audio/mpeg"
    } else if lower.ends_with(".flac") {
        "audio/flac"
    } else if lower.ends_with(".m4a") || lower.ends_with(".aac") {
        "audio/aac"
    } else if lower.ends_with(".ogg") {
        "audio/ogg"
    } else if lower.ends_with(".wav") {
        "audio/wav"
    } else {
        "application/octet-stream"
    }
}

/// Parses an HTTP `Range` header (`bytes=start-end`, `bytes=start-`, `bytes=-suffix`)
/// against a known `total_len`. Returns `Ok(Some((start, end_exclusive)))`, `Ok(None)`
/// if no Range header was present, or `Err(())` for invalid / unsatisfiable ranges.
pub fn parse_byte_range(
    header_value: Option<&str>,
    total_len: u64,
) -> std::result::Result<Option<(u64, u64)>, ()> {
    let Some(raw) = header_value else {
        return Ok(None);
    };
    let raw = raw.trim();
    let Some(spec) = raw.strip_prefix("bytes=") else {
        return Err(());
    };
    // Handle single byte range; multi-range requests are rejected with 416 or handled cleanly.
    let first_range = spec.split(',').next().unwrap_or("").trim();
    let Some((start_str, end_str)) = first_range.split_once('-') else {
        return Err(());
    };
    if total_len == 0 {
        return Err(());
    }
    if start_str.is_empty() {
        let suffix_len: u64 = end_str.parse().map_err(|_| ())?;
        if suffix_len == 0 {
            return Err(());
        }
        let start = total_len.saturating_sub(suffix_len);
        return Ok(Some((start, total_len)));
    }
    let start: u64 = start_str.parse().map_err(|_| ())?;
    if start >= total_len {
        return Err(());
    }
    let end_exclusive = if end_str.is_empty() {
        total_len
    } else {
        let end_inclusive: u64 = end_str.parse().map_err(|_| ())?;
        if end_inclusive < start {
            return Err(());
        }
        end_inclusive.saturating_add(1).min(total_len)
    };
    Ok(Some((start, end_exclusive)))
}
