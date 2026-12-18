import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/widgets/app_dialogs.dart';
import '../../../../core/ui/widgets/app_network_image.dart';
import '../../../../core/ui/widgets/attachment_preview.dart';
import '../../../../core/utils/error_message.dart';
import '../../../../core/utils/json_read.dart';
import '../../data/activity_api.dart';
import '../../domain/activity_models.dart';

const List<String> _allowedExtensions = <String>[
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'bmp',
  'heic',
  'pdf',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'csv',
  'ppt',
  'pptx',
  'txt',
  'zip',
  'rar',
  '7z',
];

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

bool _isImageFile(OSSFileInfo file) {
  final String source = file.name.isNotEmpty ? file.name : file.url;
  return _imageExtensions.contains(_extensionOf(source));
}

IconData _documentIcon(String name) {
  switch (_extensionOf(name)) {
    case 'pdf':
      return LucideIcons.fileText;
    case 'doc':
    case 'docx':
      return LucideIcons.fileText;
    case 'xls':
    case 'xlsx':
    case 'csv':
      return LucideIcons.table;
    case 'ppt':
    case 'pptx':
      return LucideIcons.presentation;
    case 'zip':
    case 'rar':
    case '7z':
      return LucideIcons.fileArchive;
    default:
      return LucideIcons.file;
  }
}

Future<void> showFinishReportSheet(
  BuildContext context, {
  required String activityId,
  required List<OSSFileInfo> attachments,
  required Future<void> Function() onChanged,
  bool reApply = false,
}) {
  final double height = MediaQuery.sizeOf(context).height * 0.92;
  return showSheet<void>(
    context: context,
    builder: (BuildContext ctx) => SizedBox(
      height: height,
      child: _FinishReportSheet(
        activityId: activityId,
        attachments: attachments,
        onChanged: onChanged,
        reApply: reApply,
      ),
    ),
  );
}

class _FinishReportSheet extends ConsumerStatefulWidget {
  const _FinishReportSheet({
    required this.activityId,
    required this.attachments,
    required this.onChanged,
    this.reApply = false,
  });

  final String activityId;

  /// Shared with the detail page so unsaved uploads survive a close.
  final List<OSSFileInfo> attachments;
  final Future<void> Function() onChanged;

  /// True when resubmitting after the finish report was rejected.
  final bool reApply;

  @override
  ConsumerState<_FinishReportSheet> createState() => _FinishReportSheetState();
}

class _FinishReportSheetState extends ConsumerState<_FinishReportSheet> {
  static const double _thumbSize = 86;
  static const int _maxFileBytes = 10 * 1024 * 1024;
  static const int _maxReportLength = 300;

  final TextEditingController _fund = TextEditingController(text: '10');
  final TextEditingController _content = TextEditingController(text: '1');
  late final List<OSSFileInfo> _attachments;

  late final ActivityApi _api;
  bool _uploading = false;
  bool _submitting = false;
  int _uploadDone = 0;
  int _uploadTotal = 0;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _api = ref.read(activityApiProvider);
    _attachments = widget.attachments;
  }

  @override
  void dispose() {
    _fund.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    if (_uploading || _submitting) return;
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: _allowedExtensions,
        dialogTitle: '选择报告附件',
      );
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
      return;
    }
    if (files.isEmpty || !mounted) return;

    final List<PlatformFile> accepted = <PlatformFile>[];
    int skipped = 0;
    for (final PlatformFile file in files) {
      int? size;
      try {
        size = file.lengthSync() ?? await file.length();
      } catch (_) {
        size = null;
      }
      if (size != null && size > _maxFileBytes) {
        skipped++;
      } else {
        accepted.add(file);
      }
    }
    if (!mounted) return;
    if (accepted.isEmpty) {
      setState(() => _error = '附件单个文件不能超过 10MB');
      return;
    }

    setState(() {
      _uploading = true;
      _uploadDone = 0;
      _uploadTotal = accepted.length;
      _error = skipped > 0 ? '已跳过 $skipped 个超过 10MB 的文件' : '';
    });

    for (final PlatformFile file in accepted) {
      OSSFileInfo? info;
      try {
        final String? path = file.path;
        final ApiResult result = path != null
            ? await _api.uploadAttachment(fileName: file.name, filePath: path)
            : await _api.uploadAttachment(
                fileName: file.name,
                bytes: await file.readAsBytes(),
              );
        result.ensureSuccess();
        final Map<String, dynamic>? data = (result.payload as Map?)
            ?.cast<String, dynamic>();
        if (data == null) throw Exception('上传返回数据为空');
        final OSSFileInfo parsed = OSSFileInfo.fromJson(data);
        if (parsed.ossId.isEmpty) throw Exception('上传返回附件 ID 为空');
        info = OSSFileInfo(
          ossId: parsed.ossId,
          url: parsed.url,
          name: parsed.name.isNotEmpty ? parsed.name : file.name,
        );
      } catch (error) {
        if (mounted) {
          setState(() => _error = '附件上传失败：${errorMessage(error)}');
        }
      }
      if (!mounted) return;
      setState(() {
        if (info != null) _attachments.add(info);
        _uploadDone++;
      });
    }

    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _removeAttachment(OSSFileInfo file) async {
    if (_uploading || _submitting) return;
    setState(() => _attachments.remove(file));
  }

  /// Rejects attachments the OSS service no longer recognises.
  Future<bool> _validateAttachments() async {
    final ApiResult result = await _api.listOssByIds(
      _attachments
          .map((OSSFileInfo file) => file.ossId)
          .toList(growable: false),
    );
    result.ensureSuccess();

    final Set<String> valid = <String>{};
    final Object? payload = result.payload;
    if (payload is List) {
      for (final Object? item in payload) {
        if (item is Map) {
          final String id = jsonText(item['ossId']);
          if (id.isNotEmpty) valid.add(id);
        }
      }
    }

    final List<OSSFileInfo> missing = _attachments
        .where((OSSFileInfo file) => !valid.contains(file.ossId))
        .toList(growable: false);
    if (missing.isEmpty) return true;
    setState(() {
      _attachments.removeWhere(
        (OSSFileInfo file) => !valid.contains(file.ossId),
      );
      _error = '部分附件已失效，请重新上传';
    });
    return false;
  }

  Future<void> _submit() async {
    if (_uploading || _submitting) return;

    final double? fund = double.tryParse(_fund.text.trim());
    if (fund == null || fund < 10 || fund > 99999999) {
      setState(() => _error = '活动经费应在 10~99999999 之间');
      return;
    }
    final String content = _content.text.trim();
    if (content.isEmpty) {
      setState(() => _error = '请输入完结报告内容');
      return;
    }
    if (content.length > _maxReportLength) {
      setState(() => _error = '完结报告不能超过 300 字');
      return;
    }
    if (_attachments.isEmpty) {
      setState(() => _error = '请至少上传一个附件');
      return;
    }

    setState(() {
      _submitting = true;
      _error = '';
    });
    try {
      if (!await _validateAttachments()) return;
      final num fundValue = fund == fund.truncateToDouble()
          ? fund.toInt()
          : fund;
      final List<String> attachmentIds = _attachments
          .map((OSSFileInfo file) => file.ossId)
          .toList(growable: false);
      final ApiResult result = widget.reApply
          ? await _api.reApplyFinishActivity(
              activityId: widget.activityId,
              fund: fundValue,
              reportContent: content,
              attachmentIds: attachmentIds,
            )
          : await _api.finishActivity(
              activityId: widget.activityId,
              fund: fundValue,
              reportContent: content,
              attachmentIds: attachmentIds,
            );
      result.ensureSuccess();
      // Submitted files now belong to the report; the detail page must not
      // recycle them when it closes.
      _attachments.clear();
      if (!mounted) return;
      await widget.onChanged();
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '提交成功',
        message: widget.reApply ? '完结报告已重新提交，等待审核' : '活动完结报告已提交，等待审核',
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Column(
      children: <Widget>[
        const _FinishSheetHeader(title: '活动完结报告'),
        Expanded(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: <Widget>[
              AppSection(
                title: '报告信息',
                icon: const Icon(LucideIcons.fileText),
                items: <Widget>[
                  _FieldTile(
                    title: '活动经费',
                    child: TextField(
                      controller: _fund,
                      enabled: !_submitting,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d{0,2}'),
                        ),
                      ],
                      decoration: const InputDecoration(
                        hintText: '10',
                        suffixText: '元',
                      ),
                    ),
                  ),
                  _FieldTile(
                    title: '活动总结',
                    child: TextField(
                      controller: _content,
                      enabled: !_submitting,
                      minLines: 4,
                      maxLines: 8,
                      inputFormatters: <TextInputFormatter>[
                        LengthLimitingTextInputFormatter(_maxReportLength),
                      ],
                      decoration: const InputDecoration(
                        hintText: '请填写活动完结报告内容',
                      ),
                    ),
                  ),
                ],
              ),
              AppSection(
                title: '报告附件',
                icon: const Icon(LucideIcons.paperclip),
                items: <Widget>[
                  AppSectionRow(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          for (final OSSFileInfo file in _attachments)
                            _AttachmentThumb(
                              file: file,
                              size: _thumbSize,
                              onRemove: () => _removeAttachment(file),
                            ),
                          _AddAttachmentTile(
                            size: _thumbSize,
                            uploading: _uploading,
                            progress: _uploadTotal > 0
                                ? '$_uploadDone/$_uploadTotal'
                                : '',
                            onTap: _pickFiles,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        _FinishActionBar(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      GlyphIcon(
                        AppGlyphs.error,
                        size: 15,
                        color: colors.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _error,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: colors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: AppButton(
                  label: '提交报告',
                  loading: _submitting,
                  onPressed: _uploading || _submitting || _attachments.isEmpty
                      ? null
                      : _submit,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FinishSheetHeader extends StatelessWidget {
  const _FinishSheetHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SizedBox(height: 10),
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: colors.onSurfaceVariant.withValues(alpha: 0.32),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: colors.onSurface,
                  ),
                ),
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.of(context).pop(),
                icon: const GlyphIcon(AppGlyphs.close, size: 19),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FinishActionBar extends StatelessWidget {
  const _FinishActionBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
          child: child,
        ),
      ),
    );
  }
}

class _FieldTile extends StatelessWidget {
  const _FieldTile({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          FilledInputTheme(
            fillColor: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _AttachmentThumb extends StatelessWidget {
  const _AttachmentThumb({
    required this.file,
    required this.size,
    required this.onRemove,
  });

  final OSSFileInfo file;
  final double size;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showAttachmentPreview(
                context,
                url: file.url,
                name: file.name,
              ),
              child: _isImageFile(file)
                  ? AppNetworkImage(
                      url: file.url,
                      width: size,
                      height: size,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      memCacheWidth: 240,
                    )
                  : Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(AppRadii.card),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.8),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            _documentIcon(
                              file.name.isNotEmpty ? file.name : file.url,
                            ),
                            size: 24,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            file.name.isNotEmpty ? file.name : '附件',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10,
                              height: 1.25,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: colors.scrim.withValues(alpha: 0.62),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: GlyphIcon(
                  AppGlyphs.close,
                  size: 14,
                  color: colors.surface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddAttachmentTile extends StatelessWidget {
  const _AddAttachmentTile({
    required this.size,
    required this.uploading,
    required this.progress,
    required this.onTap,
  });

  final double size;
  final bool uploading;
  final String progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: uploading ? null : onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.8),
          ),
        ),
        child: uploading
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const ActivityIndicator(size: 20),
                  if (progress.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        progress,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    LucideIcons.paperclip,
                    size: 24,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '添加附件',
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
