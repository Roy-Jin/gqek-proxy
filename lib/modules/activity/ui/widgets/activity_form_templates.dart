import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/toast_service.dart';
import '../../data/activity_form_store.dart';
import '../../domain/create_activity_models.dart';

/// What the user picks when leaving a form that still has content.
enum ActivityLeaveChoice { saveDraft, discard }

Future<ActivityLeaveChoice?> showLeaveDraftDialog(BuildContext context) {
  final ColorScheme colors = ColorScheme.of(context);
  return showFloatingDialog<ActivityLeaveChoice>(
    context: context,
    child: AlertDialog(
      title: '是否暂存表单？',
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(ActivityLeaveChoice.discard),
          child: Text('直接退出', style: TextStyle(color: colors.error)),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop(ActivityLeaveChoice.saveDraft),
          child: const Text('暂存表单'),
        ),
      ],
      child: Text(
        '表单还有未提交的内容，暂存后下次进入可恢复。',
        style: TextStyle(
          fontSize: 13.5,
          height: 1.55,
          color: colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

/// Returns true to restore, false to discard, null when dismissed.
Future<bool?> showRestoreDraftDialog(BuildContext context) {
  final ColorScheme colors = ColorScheme.of(context);
  return showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: '恢复上次暂存',
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('丢弃'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('恢复'),
        ),
      ],
      child: Text(
        '检测到上次暂存的表单，是否恢复填写内容？',
        style: TextStyle(
          fontSize: 13.5,
          height: 1.55,
          color: colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

Future<String?> showTemplateNameDialog(
  BuildContext context, {
  required String title,
  required String initialName,
  String confirmText = '保存',
}) {
  return showFloatingDialog<String>(
    context: context,
    child: _TemplateNameDialog(
      title: title,
      initialName: initialName,
      confirmText: confirmText,
    ),
  );
}

/// Manages this kind's templates, including saving the current form; returns
/// the chosen form to load.
Future<ActivityFormSnapshot?> showActivityTemplatesSheet(
  BuildContext context, {
  required ActivityFormStore store,
  required ActivityCreateKind kind,
  required ActivityFormSnapshot? form,
}) {
  return showAppSheet<ActivityFormSnapshot>(
    context,
    builder: (BuildContext sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.72,
      child: _TemplateSheet(store: store, kind: kind, form: form),
    ),
  );
}

class _TemplateNameDialog extends StatefulWidget {
  const _TemplateNameDialog({
    required this.title,
    required this.initialName,
    required this.confirmText,
  });

  final String title;
  final String initialName;
  final String confirmText;

  @override
  State<_TemplateNameDialog> createState() => _TemplateNameDialogState();
}

class _TemplateNameDialogState extends State<_TemplateNameDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName,
  );
  String _error = '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _confirm() {
    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入模板名称');
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AlertDialog(
      title: widget.title,
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _confirm, child: Text(widget.confirmText)),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          FilledInputTheme(
            fillColor: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            child: TextField(
              controller: _name,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _confirm(),
              inputFormatters: <TextInputFormatter>[
                LengthLimitingTextInputFormatter(activityTemplateNameMaxLength),
              ],
              decoration: const InputDecoration(
                hintText: '请输入模板名称',
                isDense: true,
              ),
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error,
                style: TextStyle(fontSize: 12, color: colors.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _TemplateSheet extends StatefulWidget {
  const _TemplateSheet({
    required this.store,
    required this.kind,
    required this.form,
  });

  final ActivityFormStore store;
  final ActivityCreateKind kind;

  /// The form to save; null when it has nothing worth keeping.
  final ActivityFormSnapshot? form;

  @override
  State<_TemplateSheet> createState() => _TemplateSheetState();
}

class _TemplateSheetState extends State<_TemplateSheet> {
  late List<ActivityTemplate> _templates = widget.store.readTemplates(
    widget.kind,
  );

  void _reload() {
    setState(() {
      _templates = widget.store.readTemplates(widget.kind);
    });
  }

  Future<void> _rename(ActivityTemplate template) async {
    final String? name = await showTemplateNameDialog(
      context,
      title: '重命名模板',
      initialName: template.name,
    );
    if (name == null || !mounted || name == template.name) return;
    if (widget.store.hasTemplate(widget.kind, name)) {
      ToastService.error('模板名称已存在');
      return;
    }
    await widget.store.renameTemplate(widget.kind, template.name, name);
    if (mounted) _reload();
  }

  Future<void> _delete(ActivityTemplate template) async {
    final bool confirmed = await showAppConfirm(
      context,
      title: '删除模板',
      message: '确定删除「${template.name}」吗？删除后无法恢复。',
      confirmText: '删除',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await widget.store.deleteTemplate(widget.kind, template.name);
    if (!mounted) return;
    _reload();
    ToastService.success('模板已删除');
  }

  Future<void> _saveCurrent() async {
    final ActivityFormSnapshot? form = widget.form;
    if (form == null) {
      ToastService.error('请先填写表单内容再保存模板');
      return;
    }
    final String typedName = form.name.trim();
    final String defaultName = typedName.isEmpty
        ? '未命名模板'
        : typedName.length > activityTemplateNameMaxLength
        ? typedName.substring(0, activityTemplateNameMaxLength)
        : typedName;
    final String? name = await showTemplateNameDialog(
      context,
      title: '保存模板',
      initialName: defaultName,
    );
    if (name == null || !mounted) return;
    if (widget.store.hasTemplate(widget.kind, name)) {
      final bool overwrite = await showAppConfirm(
        context,
        title: '覆盖模板',
        message: '已存在名为「$name」的模板，是否覆盖？',
        confirmText: '覆盖',
      );
      if (!overwrite || !mounted) return;
    }
    await widget.store.saveTemplate(
      widget.kind,
      ActivityTemplate(name: name, savedAt: DateTime.now(), form: form),
    );
    if (!mounted) return;
    _reload();
    ToastService.success('模板已保存');
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Column(
      children: <Widget>[
        const SizedBox(height: 8),
        Center(
          child: Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 18),
            decoration: BoxDecoration(
              color: colors.onSurfaceVariant.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                '模板管理',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TonalButton(
                label: '保存当前表单为模板',
                onPressed: _saveCurrent,
              ),
            ],
          ),
        ),
        Expanded(
          child: _templates.isEmpty
              ? Center(
                  child: Text(
                    '暂无模板',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  itemCount: _templates.length,
                  separatorBuilder: (BuildContext context, int index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (BuildContext context, int index) {
                    final ActivityTemplate template = _templates[index];
                    return ItemPositionProvider(
                      position: ItemPosition.startAndEnd,
                      child: AppListRow(
                        title: template.name,
                        subtitle: _savedLabel(template.savedAt),
                        leading: const AppIconBadge(
                          icon: Icon(Icons.bookmarks_outlined),
                        ),
                        onTap: () => Navigator.of(context).pop(template.form),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            IconButton(
                              tooltip: '重命名',
                              onPressed: () => _rename(template),
                              icon: const Icon(
                                Icons.drive_file_rename_outline_rounded,
                                size: 18,
                              ),
                            ),
                            IconButton(
                              tooltip: '删除',
                              onPressed: () => _delete(template),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: colors.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

String _savedLabel(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '保存于 ${value.year}-${two(value.month)}-${two(value.day)} '
      '${two(value.hour)}:${two(value.minute)}';
}
