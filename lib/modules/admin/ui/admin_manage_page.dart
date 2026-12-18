import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/scroll_registry.dart';
import 'admin_student_page.dart';

class AdminManagePage extends ConsumerStatefulWidget {
  const AdminManagePage({super.key});

  @override
  ConsumerState<AdminManagePage> createState() => _AdminManagePageState();
}

class _AdminManagePageState extends ConsumerState<AdminManagePage> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    ScrollRegistry.attach('admin-manage', _scroll);
  }

  @override
  void dispose() {
    ScrollRegistry.detach('admin-manage', _scroll);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return AppPageScaffold(
      title: '管理',
      body: ListView(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(
          16 + safe.left,
          context.appBarInset + 12,
          16 + safe.right,
          BottomInsetScope.of(context) + 24,
        ),
        children: <Widget>[
          AppSection(
            title: '学生管理',
            icon: const GlyphIcon(AppGlyphs.profiles),
            items: <Widget>[
              AppOpenRow(
                title: '学生信息管理',
                subtitle: '查看、编辑学生，重置密码',
                alwaysShowSubtitle: true,
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.profiles),
                ),
                onTap: () {
                  BaseNavigator.push<void>(context, const AdminStudentPage());
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
