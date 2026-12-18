import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/security/network_security.dart';

/// Penyimpanan cache gambar sederhana berbasis memori LRU + direktori temp OS
/// menggunakan paket yang sudah ada di proyek (`dio` dan `path`), disertai
/// pembatasan ukuran decode tekstur (`memCacheWidth` / `memCacheHeight`) melalui
/// `ResizeImage` agar GPU/Impeller tidak mendekode gambar resolusi penuh.
class ImageBytesCache {
  ImageBytesCache._();

  static final ImageBytesCache instance = ImageBytesCache._();

  static const int _maxMemoryEntries = 60;
  final Map<String, Uint8List> _memory = <String, Uint8List>{};
  final Map<String, Future<Uint8List>> _inFlight =
      <String, Future<Uint8List>>{};
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
      responseType: ResponseType.bytes,
    ),
  );

  String _diskKey(String url) {
    // FNV-1a 32-bit hash agar nama file pendek dan deterministik.
    var hash = 0x811c9dc5;
    for (final unit in url.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return 'img_${hash.toRadixString(16).padLeft(8, '0')}.bin';
  }

  File _diskFile(String url) {
    final dir = Directory(
      p.join(Directory.systemTemp.path, 'polinema_week11_img_cache'),
    );
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return File(p.join(dir.path, _diskKey(url)));
  }

  void _putMemory(String url, Uint8List bytes) {
    _memory.remove(url);
    _memory[url] = bytes;
    while (_memory.length > _maxMemoryEntries) {
      _memory.remove(_memory.keys.first);
    }
  }

  Uint8List? peekMemory(String url) => _memory[url];

  /// Membersihkan seluruh cache gambar di memori dan direktori temp (data minimization).
  Future<void> clearAll() async {
    _memory.clear();
    _inFlight.clear();
    try {
      final dir = Directory(
        p.join(Directory.systemTemp.path, 'polinema_week11_img_cache'),
      );
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Abaikan error I/O saat pembersihan direktori temp.
    }
  }

  Future<Uint8List> fetch(String url) {
    final safeUri = NetworkSecurityPolicy.validateHttpsUrl(url);
    final normalizedUrl = safeUri.toString();
    final mem = _memory[normalizedUrl];
    if (mem != null) return Future<Uint8List>.value(mem);
    return _inFlight.putIfAbsent(normalizedUrl, () async {
      try {
        final file = _diskFile(normalizedUrl);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) {
            _putMemory(normalizedUrl, bytes);
            return bytes;
          }
        }
        final res = await _dio.get<List<int>>(normalizedUrl);
        final data = res.data;
        if (data == null || data.isEmpty) {
          throw StateError('Empty image response');
        }
        final bytes = Uint8List.fromList(data);
        _putMemory(normalizedUrl, bytes);
        try {
          await file.writeAsBytes(bytes, flush: false);
        } catch (_) {
          // Kegagalan tulis disk temp tidak boleh menggagalkan render UI.
        }
        return bytes;
      } finally {
        _inFlight.remove(normalizedUrl);
      }
    });
  }
}

class AppCachedNetworkImage extends StatefulWidget {
  const AppCachedNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.memCacheWidth,
    this.memCacheHeight,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
  });

  final String imageUrl;
  final double? width;
  final double? height;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;

  @override
  State<AppCachedNetworkImage> createState() => _AppCachedNetworkImageState();
}

class _AppCachedNetworkImageState extends State<AppCachedNetworkImage> {
  late Future<Uint8List> _future;
  Uint8List? _syncBytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AppCachedNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _load();
    }
  }

  void _load() {
    _syncBytes = ImageBytesCache.instance.peekMemory(widget.imageUrl);
    _future = ImageBytesCache.instance.fetch(widget.imageUrl);
  }

  Widget _buildDecodedImage(Uint8List bytes) {
    return Image.memory(
      bytes,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      cacheWidth: widget.memCacheWidth,
      cacheHeight: widget.memCacheHeight,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => widget.errorWidget ?? const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cached = _syncBytes;
    if (cached != null) {
      return _buildDecodedImage(cached);
    }
    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return _buildDecodedImage(snapshot.data!);
        }
        if (snapshot.hasError) {
          return widget.errorWidget ?? const SizedBox.shrink();
        }
        return widget.placeholder ??
            SizedBox(
              width: widget.width,
              height: widget.height,
              child: const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
      },
    );
  }
}
