import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/toast_service.dart';
import '../../../../core/ui/widgets/team_avatar.dart';
import '../../../../core/utils/error_message.dart';
import '../../../../core/utils/json_read.dart';
import '../../../auth/state/session_controller.dart';
import '../../data/admin_common_api.dart';
import '../../domain/admin_models.dart';

/// Form row that opens a picker sheet; mirrors the app's selector rows.
class AdminPickerField extends StatelessWidget {
  const AdminPickerField({
    super.key,
    required this.title,
    required this.value,
    required this.onTap,
    this.placeholder = '请选择',
    this.required = false,
    this.loading = false,
    this.enabled = true,
    this.subtitle,
  });

  final String title;
  final String value;
  final VoidCallback? onTap;
  final String placeholder;
  final bool required;
  final bool loading;
  final bool enabled;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool hasValue = value.trim().isNotEmpty;
    return AppListRow(
      title: title,
      required: required,
      subtitle: subtitle,
      alwaysShowSubtitle: subtitle != null,
      trailing: loading
          ? const ActivityIndicator(size: 16)
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: <Widget>[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    hasValue ? value : placeholder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                GlyphIcon(
                  Glyphs.picker,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
      onTap: enabled && !loading ? onTap : null,
    );
  }
}

/// Drag handle shared by admin bottom sheets to match AppSheetBody.
class AdminSheetHandle extends StatelessWidget {
  const AdminSheetHandle({super.key});

  @override
  Widget build(BuildContext context) => const AppSheetGrabber();
}

/// Selector row with prism's liquid-glass options menu, backed by a
/// dictionary list. Fixed options never leave the device.
class AdminDictOptionsRow extends StatelessWidget {
  const AdminDictOptionsRow({
    super.key,
    required this.title,
    required this.items,
    required this.value,
    required this.onChanged,
    this.allLabel,
    this.required = false,
  });

  final String title;
  final List<AdminDictItem> items;
  final String value;
  final ValueChanged<String> onChanged;
  final String? allLabel;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final List<String> options = <String>[
      if (allLabel != null) '',
      for (final AdminDictItem item in items)
        if (item.value.isNotEmpty) item.value,
    ];
    if (options.isEmpty && value.isNotEmpty) options.add(value);
    final String current = options.contains(value)
        ? value
        : (allLabel != null ? '' : value);
    return AppOptionsRow<String>(
      title: title,
      required: required,
      options: options,
      value: current,
      textBuilder: (String option) {
        if (option.isEmpty) return allLabel ?? '请选择';
        return adminDictLabel(items, option);
      },
      onChanged: onChanged,
    );
  }
}

/// Form row with a text field inside a raised section item.
class AdminFieldTile extends StatelessWidget {
  const AdminFieldTile({
    super.key,
    required this.title,
    required this.child,
    this.required = false,
    this.hint,
  });

  final String title;
  final Widget child;
  final bool required;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppSectionRow(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text.rich(
              TextSpan(
                text: title,
                children: <InlineSpan>[
                  if (required)
                    TextSpan(
                      text: ' *',
                      style: TextStyle(color: colors.error),
                    ),
                ],
              ),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  hint!,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            FilledInputTheme(
              fillColor: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

/// Tappable row showing the value and chevron, used as an entry trigger.
class AdminValueRow extends StatelessWidget {
  const AdminValueRow({
    super.key,
    required this.title,
    required this.value,
    this.onTap,
    this.danger = false,
    this.leading,
  });

  final String title;
  final String value;
  final VoidCallback? onTap;
  final bool danger;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppListRow(
      title: title,
      subtitle: value.isEmpty ? '—' : value,
      alwaysShowSubtitle: true,
      danger: danger,
      leading: leading,
      trailing: GlyphIcon(
        Glyphs.chevronForward,
        size: 16,
        color: colors.onSurfaceVariant.withValues(alpha: 0.5),
      ),
      onTap: onTap,
    );
  }
}

class AdminAction {
  const AdminAction({
    required this.label,
    required this.value,
    this.icon,
    this.danger = false,
  });

  final String label;
  final String value;
  final Widget? icon;
  final bool danger;
}

Future<String?> showAdminActionSheet(
  BuildContext context, {
  required String title,
  required List<AdminAction> actions,
}) {
  return showAppSheet<String>(
    context,
    builder: (BuildContext sheetContext) => AppSheetBody(
      title: title,
      children: <Widget>[
        AppSection(
          items: <Widget>[
            for (final AdminAction action in actions)
              AppListRow(
                title: action.label,
                danger: action.danger,
                leading: action.icon == null
                    ? null
                    : AppIconBadge(
                        icon: action.icon!,
                        color: action.danger
                            ? ColorScheme.of(sheetContext).onErrorContainer
                            : null,
                        background: action.danger
                            ? ColorScheme.of(sheetContext).errorContainer
                            : null,
                      ),
                onTap: () => Navigator.of(sheetContext).pop(action.value),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Local option picker with an optional keyword filter.
Future<T?> showAdminChoice<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T item) labelOf,
  String Function(T item)? subtitleOf,
  String? Function(T item)? leadingAvatarOf,
  T? selected,
  String emptyText = '暂无可选项',
  bool searchable = false,
}) {
  return showAppSheet<T>(
    context,
    builder: (BuildContext sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.72,
      child: SafeArea(
        top: true,
        bottom: false,
        child: _AdminChoiceSheet<T>(
          title: title,
          items: items,
          labelOf: labelOf,
          subtitleOf: subtitleOf,
          avatarOf: leadingAvatarOf,
          selected: selected,
          emptyText: emptyText,
          searchable: searchable,
        ),
      ),
    ),
  );
}

class _AdminChoiceSheet<T> extends StatefulWidget {
  const _AdminChoiceSheet({
    required this.title,
    required this.items,
    required this.labelOf,
    required this.selected,
    required this.emptyText,
    required this.searchable,
    this.subtitleOf,
    this.avatarOf,
  });

  final String title;
  final List<T> items;
  final String Function(T item) labelOf;
  final String Function(T item)? subtitleOf;
  final String? Function(T item)? avatarOf;
  final T? selected;
  final String emptyText;
  final bool searchable;

  @override
  State<_AdminChoiceSheet<T>> createState() => _AdminChoiceSheetState<T>();
}

class _AdminChoiceSheetState<T> extends State<_AdminChoiceSheet<T>> {
  final TextEditingController _keyword = TextEditingController();

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String query = _keyword.text.trim().toLowerCase();
    final List<T> filtered = query.isEmpty
        ? widget.items
        : widget.items
              .where(
                (T item) =>
                    widget.labelOf(item).toLowerCase().contains(query) ||
                    (widget.subtitleOf?.call(item) ?? '')
                        .toLowerCase()
                        .contains(query),
              )
              .toList(growable: false);
    return Column(
      children: <Widget>[
        const SizedBox(height: 8),
        const AppSheetGrabber(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              widget.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (widget.searchable)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: SearchField(
              controller: _keyword,
              fill: colors.surfaceContainerHigh,
              height: 42,
              onChanged: (_) => setState(() {}),
              hintText: '输入关键字筛选',
            ),
          ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    widget.emptyText,
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: <Widget>[
                    AppSection(
                      items: <Widget>[
                        for (final T item in filtered)
                          AppListRow(
                            title: widget.labelOf(item),
                            subtitle: widget.subtitleOf?.call(item),
                            alwaysShowSubtitle: widget.subtitleOf != null,
                            leading: widget.avatarOf == null
                                ? null
                                : TeamAvatar(
                                    avatarUrl: widget.avatarOf!(item) ?? '',
                                    teamName: widget.labelOf(item),
                                    size: 38,
                                  ),
                            trailing: item == widget.selected
                                ? const SelectionCheck()
                                : null,
                            isSelected: item == widget.selected,
                            onTap: () => Navigator.of(context).pop(item),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Remote user search sheet backed by `getPageUserList`.
Future<AdminUserOption?> showAdminUserPicker(
  BuildContext context, {
  required String title,
  String? userType,
  String? schoolId,
}) {
  return showAppSheet<AdminUserOption>(
    context,
    builder: (BuildContext sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.72,
      child: SafeArea(
        top: true,
        bottom: false,
        child: _AdminUserPickerSheet(
          title: title,
          userType: userType,
          schoolId: schoolId,
        ),
      ),
    ),
  );
}

class _AdminUserPickerSheet extends ConsumerStatefulWidget {
  const _AdminUserPickerSheet({
    required this.title,
    this.userType,
    this.schoolId,
  });

  final String title;
  final String? userType;
  final String? schoolId;

  @override
  ConsumerState<_AdminUserPickerSheet> createState() =>
      _AdminUserPickerSheetState();
}

class _AdminUserPickerSheetState extends ConsumerState<_AdminUserPickerSheet> {
  final TextEditingController _keyword = TextEditingController();
  List<AdminUserOption> _results = const <AdminUserOption>[];
  bool _searching = false;
  bool _searched = false;
  String _error = '';

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final String query = _keyword.text.trim();
    if (query.isEmpty) {
      setState(() => _error = '请输入姓名或学号');
      return;
    }
    setState(() {
      _searching = true;
      _error = '';
    });
    try {
      final String schoolId =
          (widget.schoolId != null && widget.schoolId!.isNotEmpty)
          ? widget.schoolId!
          : adminSchoolId(ref);
      final List<AdminUserOption> list = await ref
          .read(adminCommonApiProvider)
          .searchUsers(
            schoolId: schoolId,
            userName: query,
            userType: widget.userType,
          );
      if (!mounted) return;
      setState(() {
        _results = list;
        _searched = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _results = const <AdminUserOption>[];
        _searched = true;
        _error = errorMessage(error);
      });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: <Widget>[
          const AppSheetGrabber(),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    widget.title,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: SearchField(
                    controller: _keyword,
                    autofocus: true,
                    fill: colors.surfaceContainerHigh,
                    height: 46,
                    onSubmitted: _search,
                    hintText: '输入姓名搜索',
                  ),
                ),
                const SizedBox(width: 10),
                AppButton(
                  label: '搜索',
                  height: 46,
                  loading: _searching,
                  onPressed: _search,
                ),
              ],
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error,
                  style: TextStyle(fontSize: 12, color: colors.error),
                ),
              ),
            ),
          Expanded(
            child: _searching
                ? const Center(child: ActivityIndicator())
                : _results.isEmpty
                ? Center(
                    child: Text(
                      _searched ? '没有找到匹配的人员' : '搜索后选择人员',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    itemCount: _results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int index) {
                      final AdminUserOption user = _results[index];
                      return ItemPositionProvider(
                        position: ItemPosition.startAndEnd,
                        child: AppListRow(
                          title: user.displayName,
                          subtitle: user.userId,
                          alwaysShowSubtitle: true,
                          leading: const AppIconBadge(
                            icon: GlyphIcon(AppGlyphs.account),
                          ),
                          onTap: () => Navigator.of(context).pop(user),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

String adminSchoolId(WidgetRef ref) {
  final String sessionSchool = ref.read(sessionProvider).user?.schoolId ?? '';
  if (sessionSchool.isNotEmpty) return sessionSchool;
  final Map<String, dynamic>? json = ref
      .read(appStorageProvider)
      .readJson('app-selected-school');
  final String selected = jsonText(json?['schoolId']);
  return selected.isNotEmpty ? selected : AppConfig.defaultSchoolId;
}

String adminUserId(WidgetRef ref) =>
    ref.read(sessionProvider).user?.userId ?? '';

/// Remote class search sheet backed by `queryClassList`.
Future<AdminClassOption?> showAdminClassPicker(
  BuildContext context, {
  String? schoolId,
}) {
  return showAppSheet<AdminClassOption>(
    context,
    builder: (BuildContext sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.72,
      child: SafeArea(
        top: true,
        bottom: false,
        child: _AdminClassPickerSheet(schoolId: schoolId),
      ),
    ),
  );
}

class _AdminClassPickerSheet extends ConsumerStatefulWidget {
  const _AdminClassPickerSheet({this.schoolId});

  final String? schoolId;

  @override
  ConsumerState<_AdminClassPickerSheet> createState() =>
      _AdminClassPickerSheetState();
}

class _AdminClassPickerSheetState
    extends ConsumerState<_AdminClassPickerSheet> {
  final TextEditingController _keyword = TextEditingController();
  List<AdminClassOption> _results = const <AdminClassOption>[];
  bool _searching = false;
  String _error = '';

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _error = '';
    });
    try {
      final String schoolId =
          (widget.schoolId != null && widget.schoolId!.isNotEmpty)
          ? widget.schoolId!
          : adminSchoolId(ref);
      final List<AdminClassOption> list = await ref
          .read(adminCommonApiProvider)
          .searchClasses(schoolId: schoolId, className: _keyword.text.trim());
      if (!mounted) return;
      setState(() => _results = list);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _results = const <AdminClassOption>[];
        _error = errorMessage(error);
      });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: <Widget>[
          const AppSheetGrabber(),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    '选择班级',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: SearchField(
                    controller: _keyword,
                    autofocus: true,
                    fill: colors.surfaceContainerHigh,
                    height: 46,
                    onSubmitted: _search,
                    hintText: '输入班级名称搜索',
                  ),
                ),
                const SizedBox(width: 10),
                AppButton(
                  label: '搜索',
                  height: 46,
                  loading: _searching,
                  onPressed: _search,
                ),
              ],
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error,
                  style: TextStyle(fontSize: 12, color: colors.error),
                ),
              ),
            ),
          Expanded(
            child: _searching
                ? const Center(child: ActivityIndicator())
                : _results.isEmpty
                ? Center(
                    child: Text(
                      '搜索后选择班级',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    itemCount: _results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int index) {
                      final AdminClassOption item = _results[index];
                      return ItemPositionProvider(
                        position: ItemPosition.startAndEnd,
                        child: AppListRow(
                          title: item.className,
                          subtitle: item.classId,
                          alwaysShowSubtitle: true,
                          leading: const AppIconBadge(
                            icon: GlyphIcon(AppGlyphs.resources),
                          ),
                          onTap: () => Navigator.of(context).pop(item),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Simple single/multi-line input dialog used for reasons and scores.
Future<String?> showAdminInputDialog(
  BuildContext context, {
  required String title,
  String? message,
  String hint = '',
  String initial = '',
  int maxLines = 1,
  int maxLength = 300,
  String confirmText = '确定',
}) {
  return showFloatingDialog<String>(
    context: context,
    child: _AdminInputDialog(
      title: title,
      message: message,
      hint: hint,
      initial: initial,
      maxLines: maxLines,
      maxLength: maxLength,
      confirmText: confirmText,
    ),
  );
}

/// Audit confirmation: 驳回 | 通过. Choosing 驳回 opens a required reason
/// input. Returns the chosen status ('1' 通过 / '2' 驳回) with the reason, or
/// null when cancelled.
Future<({String status, String option})?> showAdminAuditDialog(
  BuildContext context, {
  required String title,
  String? message,
}) async {
  final ColorScheme colors = ColorScheme.of(context);
  final String? status = await showFloatingDialog<String>(
    context: context,
    child: AlertDialog(
      title: title,
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop('2'),
          child: const Text('驳回'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop('1'),
          child: const Text('通过'),
        ),
      ],
      child: message == null
          ? null
          : Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.55,
                color: colors.onSurfaceVariant,
              ),
            ),
    ),
  );
  if (status == null || !context.mounted) return null;
  if (status == '1') return (status: '1', option: '');
  while (true) {
    final String? reason = await showAdminInputDialog(
      context,
      title: '驳回原因',
      message: '请说明驳回理由（必填）',
      hint: '请输入驳回原因',
      maxLines: 4,
      maxLength: 200,
      confirmText: '确认驳回',
    );
    if (reason == null || !context.mounted) return null;
    final String trimmed = reason.trim();
    if (trimmed.isNotEmpty) return (status: '2', option: trimmed);
    ToastService.error('驳回时必须填写驳回理由');
  }
}

class _AdminInputDialog extends StatefulWidget {
  const _AdminInputDialog({
    required this.title,
    required this.message,
    required this.hint,
    required this.initial,
    required this.maxLines,
    required this.maxLength,
    required this.confirmText,
  });

  final String title;
  final String? message;
  final String hint;
  final String initial;
  final int maxLines;
  final int maxLength;
  final String confirmText;

  @override
  State<_AdminInputDialog> createState() => _AdminInputDialogState();
}

class _AdminInputDialogState extends State<_AdminInputDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(widget.confirmText),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                widget.message!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          FilledInputTheme(
            fillColor: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            child: TextField(
              controller: _controller,
              autofocus: true,
              minLines: widget.maxLines > 1 ? widget.maxLines : 1,
              maxLines: widget.maxLines,
              maxLength: widget.maxLength,
              decoration: InputDecoration(hintText: widget.hint),
            ),
          ),
        ],
      ),
    );
  }
}
