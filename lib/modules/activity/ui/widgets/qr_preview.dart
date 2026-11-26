import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/utils/error_message.dart';

/// Full-screen QR preview: activity name on top, the code in the middle,
/// and the action label (报名 / 签到 / 签退) below it.
Future<void> showQrPreview(
  BuildContext context, {
  required String title,
  required String action,
  String? data,
  Future<String> Function()? loader,
}) {
  // The preview owns the whole screen so the black plate reaches the status
  // bar on every theme, instead of the alert frame's page-coloured margins.
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: const Color(0xFF000000),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) => _QrPreviewDialog(
          title: title,
          action: action,
          data: data,
          loader: loader,
        ),
    transitionBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            ),
            child: child,
          );
        },
  );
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

class _QrPreviewDialog extends StatefulWidget {
  const _QrPreviewDialog({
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
  State<_QrPreviewDialog> createState() => _QrPreviewDialogState();
}

class _QrPreviewDialogState extends State<_QrPreviewDialog> {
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
    final double width = MediaQuery.sizeOf(context).width - 72;
    final double box = width > 280 ? 280 : width;

    // A pure black viewer, the way the app previews scan codes: the code is
    // centred on black, the title and action sit around it, and a tap closes.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).maybePop(),
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: SafeArea(
          child: AnimatedPadding(
            padding: MediaQuery.viewInsetsOf(context),
            duration: Duration.zero,
            child: Align(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (widget.title.isNotEmpty)
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: box,
                    height: box,
                    child: Center(child: _buildContent(box)),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.action,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(double box) {
    if (widget.data != null) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: _QrPainter(data: widget.data!),
        ),
      );
    }
    if (_failed) {
      return _QrRetry(message: _error, onRetry: _load);
    }
    if (_loading || _url.isEmpty) {
      return const ActivityIndicator(size: 26, color: Colors.white);
    }
    if (_url.startsWith('data:image')) {
      final Uint8List? bytes = _decodeDataUrl(_url);
      if (bytes == null) {
        return _QrRetry(message: '二维码数据无效', onRetry: _load);
      }
      return Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true);
    }
    return CachedNetworkImage(
      imageUrl: _url,
      width: box,
      height: box,
      fit: BoxFit.contain,
      fadeInDuration: const Duration(milliseconds: 160),
      placeholder: (BuildContext context, String _) =>
          const ActivityIndicator(size: 26, color: Colors.white),
      errorWidget: (BuildContext context, String _, Object __) =>
          _QrRetry(message: '二维码图片加载失败', onRetry: _load),
    );
  }
}

/// Error plate kept inside the black frame so the dialog never closes on a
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
            Icons.image_not_supported_outlined,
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
          TonalButton(label: '重试', onPressed: onRetry),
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
