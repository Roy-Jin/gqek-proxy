import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/native_service.dart';
import 'app_network_image.dart';

const Set<String> _imageExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'bmp',
  'heic',
  'heif',
};

String _extensionOf(String source) {
  final int dot = source.lastIndexOf('.');
  if (dot < 0 || dot == source.length - 1) return '';
  return source.substring(dot + 1).toLowerCase();
}

/// Whether [name] (or [url] when the name has no extension) looks like an
/// image that can be shown in the full-screen viewer.
bool isImageAttachment(String name, String url) {
  final String source = name.isNotEmpty ? name : url;
  return _imageExtensions.contains(_extensionOf(source));
}

/// Previews an attachment: images open in a full-screen viewer, other files
/// open in the in-app browser. No-ops on an empty [url].
Future<void> showAttachmentPreview(
  BuildContext context, {
  required String url,
  String name = '',
}) async {
  final String target = url.trim();
  if (target.isEmpty) return;
  if (isImageAttachment(name, target)) {
    await showFloatingDialog<void>(
      context: context,
      child: _AttachmentPreviewView(url: target, name: name.trim()),
    );
  } else {
    await NativeService.openExternal(target);
  }
}

class _AttachmentPreviewView extends StatelessWidget {
  const _AttachmentPreviewView({required this.url, this.name = ''});

  final String url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SizedBox.expand(
      child: ColoredBox(
        color: colors.scrim.withValues(alpha: 0.9),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: AppNetworkImage(url: url, fit: BoxFit.contain),
              ),
            ),
            if (name.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: IgnorePointer(
                  child: Center(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.inverseSurface.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 8,
              right: 8,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(
                    LucideIcons.x,
                    size: 24,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
