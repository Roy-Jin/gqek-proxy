import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/oss_service.dart';
import '../design/design.dart';
import 'app_network_image.dart';

/// Square team/organization avatar backed by the shared OSS URL cache.
class TeamAvatar extends ConsumerStatefulWidget {
  const TeamAvatar({
    super.key,
    required this.avatarUrl,
    required this.teamName,
    this.size = 56,
  });

  /// A full URL or an OSS file id; ids are resolved through [OssService].
  final String avatarUrl;
  final String teamName;
  final double size;

  @override
  ConsumerState<TeamAvatar> createState() => _TeamAvatarState();
}

class _TeamAvatarState extends ConsumerState<TeamAvatar> {
  String _url = '';

  @override
  void initState() {
    super.initState();
    _apply(widget.avatarUrl);
  }

  @override
  void didUpdateWidget(TeamAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatarUrl != widget.avatarUrl) {
      _apply(widget.avatarUrl);
    }
  }

  void _apply(String raw) {
    if (raw.isEmpty) {
      _url = '';
      return;
    }
    if (_isRemote(raw)) {
      _url = raw;
      return;
    }
    // Cached ids paint on the first frame; misses resolve in the background.
    final String cached = ref.read(ossServiceProvider).cachedUrl(raw);
    _url = cached;
    if (cached.isEmpty) _resolve(raw);
  }

  Future<void> _resolve(String raw) async {
    try {
      final String url = await ref.read(ossServiceProvider).resolveUrl(raw);
      if (!mounted || widget.avatarUrl != raw || url.isEmpty) return;
      setState(() => _url = url);
    } catch (_) {
      // Keep the initial fallback when the lookup fails.
    }
  }

  static bool _isRemote(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String url = _url;
    final double size = widget.size;
    if (url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: SizedBox(
          width: size,
          height: size,
          child: AppNetworkImage(
            url: url,
            fit: BoxFit.cover,
            memCacheWidth: (size * 3).round(),
          ),
        ),
      );
    }
    final String initial = widget.teamName.isEmpty
        ? 'LOGO'
        : widget.teamName.substring(0, 1).toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        maxLines: 1,
        style: TextStyle(
          fontSize: size * 0.3,
          fontWeight: FontWeight.w700,
          color: colors.onPrimaryContainer,
        ),
      ),
    );
  }
}
