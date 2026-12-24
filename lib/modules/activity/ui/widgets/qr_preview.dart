import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/services/cache_service.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/utils/error_message.dart';

/// Full-screen QR viewer: activity name on top, the code in the middle,
/// and a large action banner (报名 / 签到 / 签退) below it.
///
/// Opened through [OpenContainer] so the row expands into the page.
class QrPreviewPage extends StatefulWidget {
  const QrPreviewPage({
    super.key,
    required this.title,
    required this.action,
    this.data,
    this.loader,
  });

  final String title;
  final String action;
  final String? data;
  final Future<String> Function()? loader;

  @override
  State<QrPreviewPage> createState() => _QrPreviewPageState();
}

/// Server QR images arrive as full URLs, but uploaded files are sometimes
/// described relative to the API host; anchor those so they still load.
String _resolveQrUrl(String raw) {
  if (raw.startsWith('data:')) return raw;
  if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
  if (raw.startsWith('//')) return 'https:$raw';
  final Uri base = Uri.parse(AppConfig.apiBaseUrl);
  final String basePath = base.path.replaceAll(RegExp(r'/+$'), '');
  if (basePath.isNotEmpty && raw.startsWith('$basePath/')) {
    return '${base.origin}$raw';
  }
  return raw.startsWith('/') ? '$base$raw' : '$base/$raw';
}

/// Some backends hand the code back inline; decode it for [Image.memory].
Uint8List? _decodeDataUrl(String url) {
  try {
    final int comma = url.indexOf(',');
    if (comma < 0 || !url.substring(0, comma).contains('base64')) return null;
    final Uint8List bytes = base64Decode(url.substring(comma + 1));
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

class _QrPreviewPageState extends State<QrPreviewPage> {
  String _url = '';
  bool _loading = false;
  bool _failed = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    if (widget.loader != null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _error = '';
    });
    try {
      final String raw = (await widget.loader!.call()).trim();
      if (raw.isEmpty) throw Exception('暂未获取到二维码');
      final String url = _resolveQrUrl(raw);
      if (!mounted) return;
      setState(() {
        _url = url;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
        _error = errorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width - 64;
    final double box = width > 300 ? 300 : width;

    // A pure black viewer, the way the app previews scan codes: the code is
    // centred on black, the title and action sit around it, and a tap closes.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).maybePop(),
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: SafeArea(
          child: Align(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (widget.title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                        color: Colors.white,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                SizedBox(
                  width: box,
                  height: box,
                  child: _buildContent(box),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    widget.action,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      letterSpacing: 2,
                      color: Colors.black,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(double box) {
    if (widget.data != null) {
      return ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: _QrPainter(data: widget.data!),
        ),
      );
    }
    if (_failed) {
      return _QrRetry(message: _error, onRetry: _load);
    }
    if (_loading || _url.isEmpty) {
      return const Center(
        child: ActivityIndicator(size: 26, color: Colors.white),
      );
    }
    if (_url.startsWith('data:image')) {
      final Uint8List? bytes = _decodeDataUrl(_url);
      if (bytes == null) {
        return _QrRetry(message: '二维码数据无效', onRetry: _load);
      }
      return ColoredBox(
        color: Colors.white,
        child: Image.memory(
          bytes,
          width: box,
          height: box,
          fit: BoxFit.contain,
          gaplessPlayback: true,
        ),
      );
    }
    return ColoredBox(
      color: Colors.white,
      child: CachedNetworkImage(
        imageUrl: _url,
        cacheManager: CacheService.imageCache,
        width: box,
        height: box,
        fit: BoxFit.contain,
        fadeInDuration: const Duration(milliseconds: 160),
        placeholder: (BuildContext context, String _) => const Center(
          child: ActivityIndicator(size: 26, color: Color(0x61000000)),
        ),
        errorWidget: (BuildContext context, String _, Object _) =>
            _QrRetry(message: '二维码图片加载失败', onRetry: _load),
      ),
    );
  }
}

/// Error plate kept inside the black frame so the viewer never closes on a
/// transient image failure, and the retry is one tap away.
class _QrRetry extends StatelessWidget {
  const _QrRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            LucideIcons.imageOff,
            size: 30,
            color: Colors.white.withValues(alpha: 0.55),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            label: '重试',
            tone: AppButtonTone.neutral,
            height: 32,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _QrPainter extends StatelessWidget {
  const _QrPainter({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    return QrImageView(
      data: data,
      version: QrVersions.auto,
      padding: const EdgeInsets.all(8),
      backgroundColor: Colors.white,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Colors.black,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Colors.black,
      ),
      errorStateBuilder: (BuildContext context, Object? error) {
        return const Center(
          child: Text(
            '二维码生成失败',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        );
      },
    );
  }
}
