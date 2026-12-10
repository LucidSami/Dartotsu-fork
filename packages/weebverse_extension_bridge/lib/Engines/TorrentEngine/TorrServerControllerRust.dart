import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:ffi/ffi.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'Exceptions.dart';
import 'Models/TorrentInfo.dart';
import 'Models/TorrServerSettings.dart';
import 'PortFinder.dart';
import 'RestClient.dart';
import 'TorrServerController.dart';

typedef _StartNative = Int32 Function(
  Uint16 port,
  Pointer<Utf8> dataDir,
  Uint64 cacheBytes,
);
typedef _StartDart = int Function(
  int port,
  Pointer<Utf8> dataDir,
  int cacheBytes,
);

typedef _StopNative = Void Function();
typedef _StopDart = void Function();

typedef _IsRunningNative = Int32 Function();
typedef _IsRunningDart = int Function();

/// In-process Rust `librqbit` implementation of [TorrServerController] for
/// Android, Linux, and Windows.
///
/// Exposes a localhost TorrServer-compatible HTTP range-streaming API via
/// `libweebverse_torrent` without spawning a Go subprocess.
class TorrServerControllerRust implements TorrServerController {
  static DynamicLibrary? _cachedLib;
  static bool _loadAttempted = false;

  static DynamicLibrary? _tryLoadLibrary() {
    if (_loadAttempted) return _cachedLib;
    _loadAttempted = true;
    final candidates = <String>[];
    if (Platform.isAndroid) {
      candidates.add('libweebverse_torrent.so');
    } else if (Platform.isLinux) {
      candidates.add('libweebverse_torrent.so');
      try {
        final exeDir = File(Platform.resolvedExecutable).parent.path;
        candidates.add('$exeDir/lib/libweebverse_torrent.so');
      } catch (_) {}
    } else if (Platform.isWindows) {
      candidates.add('weebverse_torrent.dll');
      try {
        final exeDir = File(Platform.resolvedExecutable).parent.path;
        candidates.add('$exeDir${Platform.pathSeparator}weebverse_torrent.dll');
      } catch (_) {}
    }

    for (final path in candidates) {
      try {
        _cachedLib = DynamicLibrary.open(path);
        return _cachedLib;
      } catch (_) {}
    }
    _cachedLib = null;
    return null;
  }

  /// Returns true when the bundled native Rust torrent library can be opened
  /// cleanly on this platform and process.
  static bool get isAvailable {
    if (!Platform.isAndroid && !Platform.isLinux && !Platform.isWindows) {
      return false;
    }
    final lib = _tryLoadLibrary();
    if (lib == null) return false;
    try {
      lib.lookup<NativeFunction<_StartNative>>('weebverse_torrent_start');
      lib.lookup<NativeFunction<_StopNative>>('weebverse_torrent_stop');
      lib.lookup<NativeFunction<_IsRunningNative>>(
        'weebverse_torrent_is_running',
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  int? _port;
  Uri? _baseUrl;
  TorrServerRestClient? _restClient;
  bool _isRunning = false;
  Future<void>? _startFuture;
  AppLifecycleListener? _lifecycleListener;

  @override
  bool get isRunning => _isRunning;

  @override
  Uri? get baseUrl => _baseUrl;

  @override
  int? get port => _port;

  @override
  Future<void> start({
    int? port,
    TorrServerSettings? settings,
    Directory? dataDir,
    List<String>? extraArgs,
    String? customBinaryPath,
  }) {
    if (_isRunning) {
      return Future.error(
        const TorrServerStartException('Rust torrent engine is already running'),
      );
    }
    final inFlight = _startFuture;
    if (inFlight != null) return inFlight;

    final future = _startImpl(
      port: port,
      settings: settings,
      dataDir: dataDir,
    );
    return _startFuture = future.whenComplete(() => _startFuture = null);
  }

  Future<void> _startImpl({
    int? port,
    TorrServerSettings? settings,
    Directory? dataDir,
  }) async {
    final lib = _tryLoadLibrary();
    if (lib == null) {
      throw const TorrServerStartException(
        'Native weebverse_torrent library is unavailable',
      );
    }

    final startFn =
        lib.lookupFunction<_StartNative, _StartDart>('weebverse_torrent_start');

    final resolvedDataDir = dataDir ?? await _getDefaultDataDir();
    if (!await resolvedDataDir.exists()) {
      await resolvedDataDir.create(recursive: true);
    }

    final requestedPort = port ??
        (await PortFinder.isPortAvailable(8090) ? 8090 : 0);
    final cacheBytes = settings?.cacheSize ?? (64 * 1024 * 1024);

    final dirPtr = resolvedDataDir.path.toNativeUtf8();
    late final int boundPort;
    try {
      boundPort = startFn(requestedPort, dirPtr, cacheBytes);
    } finally {
      calloc.free(dirPtr);
    }

    if (boundPort <= 0) {
      throw TorrServerStartException(
        'Failed to start in-process Rust torrent engine (code $boundPort)',
      );
    }

    _port = boundPort;
    _baseUrl = Uri.parse('http://127.0.0.1:$boundPort');
    _restClient = TorrServerRestClient(_baseUrl!);

    try {
      await _waitForServerReady(const Duration(seconds: 10));
      _isRunning = true;
      _setupLifecycleHooks();

      if (settings != null) {
        try {
          await _restClient!.setSettings(settings);
        } catch (_) {}
      }
    } catch (e) {
      await stop();
      if (e is TorrServerException) rethrow;
      throw TorrServerStartException(
        'Rust torrent engine failed healthcheck: $e',
        e,
      );
    }
  }

  @override
  Future<void> stop() async {
    _disposeLifecycleHooks();
    final restClient = _restClient;

    _isRunning = false;
    _baseUrl = null;
    _port = null;
    _restClient = null;

    if (restClient != null) {
      try {
        await restClient.shutdown(timeout: const Duration(seconds: 1));
      } catch (_) {}
      restClient.close();
    }

    final lib = _tryLoadLibrary();
    if (lib != null) {
      try {
        final stopFn =
            lib.lookupFunction<_StopNative, _StopDart>('weebverse_torrent_stop');
        stopFn();
      } catch (_) {}
    }
  }

  @override
  Future<TorrentInfo> addTorrent({
    String? magnet,
    Uint8List? torrentFile,
    String? title,
    String? category,
    String? poster,
    String? data,
    bool saveToDb = false,
  }) async {
    _ensureRunning();
    if (magnet != null && magnet.isNotEmpty) {
      return _restClient!.addTorrent(
        link: magnet,
        title: title,
        category: category,
        poster: poster,
        data: data,
        saveToDb: saveToDb,
      );
    } else if (torrentFile != null && torrentFile.isNotEmpty) {
      return _restClient!.uploadTorrentFile(
        torrentBytes: torrentFile,
        title: title,
        category: category,
        poster: poster,
        data: data,
        saveToDb: saveToDb,
      );
    }
    throw const TorrServerInvalidTorrentException(
      'Either magnet URI or torrentFile bytes must be provided',
    );
  }

  @override
  Future<List<TorrentInfo>> listTorrents() {
    _ensureRunning();
    return _restClient!.listTorrents();
  }

  @override
  Future<TorrentInfo> getTorrent(String hash) {
    _ensureRunning();
    return _restClient!.getTorrent(hash);
  }

  @override
  Future<void> removeTorrent(String hash) {
    _ensureRunning();
    return _restClient!.removeTorrent(hash);
  }

  @override
  Future<void> dropTorrent(String hash) {
    _ensureRunning();
    return _restClient!.dropTorrent(hash);
  }

  @override
  Future<void> setTorrent(
    String hash, {
    String? title,
    String? poster,
    String? category,
    String? data,
  }) {
    _ensureRunning();
    return _restClient!.setTorrent(
      hash,
      title: title,
      poster: poster,
      category: category,
      data: data,
    );
  }

  @override
  Uri streamUrl(
    String hash, {
    int fileIndex = 0,
    String? fileName,
    bool preload = false,
  }) {
    _ensureRunning();
    return _restClient!.streamUrl(
      hash,
      fileIndex: fileIndex,
      fileName: fileName,
      preload: preload,
    );
  }

  @override
  Future<TorrServerSettings> getSettings() {
    _ensureRunning();
    return _restClient!.getSettings();
  }

  @override
  Future<void> setSettings(TorrServerSettings settings) {
    _ensureRunning();
    return _restClient!.setSettings(settings);
  }

  @override
  Future<void> setDefaultSettings() {
    _ensureRunning();
    return _restClient!.setDefaultSettings();
  }

  @override
  Future<String> echo() {
    _ensureRunning();
    return _restClient!.echo();
  }

  void _ensureRunning() {
    if (!_isRunning || _restClient == null) {
      throw const TorrServerProcessException(
        'Rust torrent engine is not running',
      );
    }
  }

  Future<void> _waitForServerReady(Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      try {
        await _restClient!.echo(timeout: const Duration(milliseconds: 400));
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    throw TorrServerStartException(
      'Rust torrent engine failed to respond within ${timeout.inSeconds} seconds',
    );
  }

  void _setupLifecycleHooks() {
    try {
      _lifecycleListener ??= AppLifecycleListener(
        onDetach: () {
          unawaited(stop());
        },
        onExitRequested: () async {
          await stop();
          return AppExitResponse.exit;
        },
      );
    } catch (_) {}
  }

  void _disposeLifecycleHooks() {
    try {
      _lifecycleListener?.dispose();
    } catch (_) {}
    _lifecycleListener = null;
  }

  Future<Directory> _getDefaultDataDir() async {
    try {
      final tempDir = await getTemporaryDirectory();
      return Directory('${tempDir.path}/weebverse_torrent');
    } catch (_) {
      return Directory('${Directory.systemTemp.path}/weebverse_torrent');
    }
  }
}
