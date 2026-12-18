import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/widgets/app_network_image.dart';
import '../../../../core/utils/error_message.dart';
import '../../../activity/domain/activity_models.dart';
import '../../data/admin_activity_api.dart';
import '../../domain/admin_models.dart';

Future<bool?> showAdminFinishReportSheet(
  BuildContext context, {
  required String activityId,
  bool reApply = false,
}) {
  return showAppSheet<bool>(
    context,
    builder: (BuildContext sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.9,
      child: SafeArea(
        top: true,
        bottom: false,
        child: _AdminFinishReportSheet(
          activityId: activityId,
          reApply: reApply,
        ),
      ),
    ),
  );
}

class _AdminFinishReportSheet extends ConsumerStatefulWidget {
  const _AdminFinishReportSheet({
    required this.activityId,
    required this.reApply,
  });

  final String activityId;
  final bool reApply;

  @override
  ConsumerState<_AdminFinishReportSheet> createState() =>
      _AdminFinishReportSheetState();
}

class _AdminFinishReportSheetState
    extends ConsumerState<_AdminFinishReportSheet> {
  final TextEditingController _fund = TextEditingController(text: '0');
  final TextEditingController _content = TextEditingController();
  final List<OSSFileInfo> _attachments = <OSSFileInfo>[];
  bool _uploading = false;
  bool _submitting = false;
  String _error = '';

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
        type: FileType.any,
        dialogTitle: '选择报告附件',
      );
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
      return;
    }
    if (files.isEmpty || !mounted) return;
    setState(() {
      _uploading = true;
      _error = '';
    });
    final AdminActivityApi api = ref.read(adminActivityApiProvider);
    for (final PlatformFile file in files) {
      try {
        final String? path = file.path;
        final ApiResult result = path != null
            ? await api.uploadAttachment(fileName: file.name, filePath: path)
            : await api.uploadAttachment(
                fileName: file.name,
                bytes: await file.readAsBytes(),
              );
        result.ensureSuccess();
        final Map<String, dynamic>? data = adminPayloadMap(result);
        if (data == null) throw Exception('上传返回数据为空');
        final OSSFileInfo info = OSSFileInfo.fromJson(data);
        if (info.ossId.isEmpty) throw Exception('上传返回附件 ID 为空');
        if (!mounted) return;
        setState(() {
          _attachments.add(
            OSSFileInfo(
              ossId: info.ossId,
              url: info.url,
              name: info.name.isNotEmpty ? info.name : file.name,
            ),
          );
        });
      } catch (error) {
        if (mounted) setState(() => _error = '附件上传失败：${errorMessage(error)}');
      }
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _submit() async {
    if (_uploading || _submitting) return;
    final String fund = _fund.text.trim();
    if (!RegExp(r'^[0-9]{1,10}(\.[0-9]{1,2})?$').hasMatch(fund)) {
      setState(() => _error = '活动经费格式不正确（最多 10 位整数、2 位小数）');
      return;
    }
    final String content = _content.text.trim();
    if (content.isEmpty) {
      setState(() => _error = '请输入完结报告内容');
      return;
    }
    if (content.length > 300) {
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
      final ApiResult result = await ref
          .read(adminActivityApiProvider)
          .submitFinishReport(
            reApply: widget.reApply,
            activityId: widget.activityId,
            fund: fund,
            reportContent: content,
            attachmentIds: _attachments
                .map((OSSFileInfo item) => item.ossId)
                .toList(growable: false),
          );
      result.ensureSuccess();
      if (mounted) Navigator.of(context).pop(true);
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
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 10, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  widget.reApply ? '重新提交完结报告' : '提交完结报告',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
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
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: <Widget>[
              AppSection(
                title: '报告信息',
                icon: const GlyphIcon(AppGlyphs.requests, size: 16),
                items: <Widget>[
                  _SheetField(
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
                      decoration: const InputDecoration(suffixText: '元'),
                    ),
                  ),
                  _SheetField(
                    title: '活动总结',
                    child: TextField(
                      controller: _content,
                      enabled: !_submitting,
                      minLines: 4,
                      maxLines: 8,
                      inputFormatters: <TextInputFormatter>[
                        LengthLimitingTextInputFormatter(300),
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
                icon: const GlyphIcon(AppGlyphs.importFile, size: 16),
                items: <Widget>[
                  AppSectionRow(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          for (final OSSFileInfo file in _attachments)
                            _AttachmentChip(
                              file: file,
                              onRemove: _uploading || _submitting
                                  ? null
                                  : () => setState(
                                      () => _attachments.remove(file),
                                    ),
                            ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _uploading ? null : _pickFiles,
                            child: Container(
                              width: 86,
                              height: 86,
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.card,
                                ),
                                border: Border.all(
                                  color: colors.outlineVariant,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: _uploading
                                  ? const ActivityIndicator(size: 20)
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        GlyphIcon(
                                          AppGlyphs.importFile,
                                          size: 22,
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
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error,
                    style: TextStyle(fontSize: 12.5, color: colors.error),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: AppButton(
                label: '提交报告',
                loading: _submitting,
                onPressed: _uploading || _submitting || _attachments.isEmpty
                    ? null
                    : _submit,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SheetField extends StatelessWidget {
  const _SheetField({required this.title, required this.child});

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

class _AttachmentChip extends StatelessWidget {
  const _AttachmentChip({required this.file, this.onRemove});

  final OSSFileInfo file;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool isImage =
        file.url.startsWith('http://') || file.url.startsWith('https://');
    return SizedBox(
      width: 86,
      height: 86,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: isImage
                ? AppNetworkImage(
                    url: file.url,
                    width: 86,
                    height: 86,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  )
                : Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      file.name.isEmpty ? '附件' : file.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
          ),
          if (onRemove != null)
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: colors.scrim.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: GlyphIcon(
                    AppGlyphs.close,
                    size: 13,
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
