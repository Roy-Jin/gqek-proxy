import 'admin_models.dart';

/// Built-in dictionaries for fixed admin enums. Using local values avoids
/// requesting the same dictionary endpoints each time a picker is opened.
class AdminDicts {
  AdminDicts._();

  /// Fallback for the backend `sys_status` dictionary. The live dictionary is
  /// preferred (and fetched), so labels always follow the server.
  static const List<AdminDictItem> sysStatus = <AdminDictItem>[
    AdminDictItem(label: '未激活', value: '0'),
    AdminDictItem(label: '正常', value: '1'),
    AdminDictItem(label: '休学', value: '2'),
    AdminDictItem(label: '毕业', value: '3'),
    AdminDictItem(label: '其它', value: '4'),
    AdminDictItem(label: '禁用', value: '5'),
    AdminDictItem(label: '删除', value: '6'),
  ];

  static const List<AdminDictItem> sysUserSex = <AdminDictItem>[
    AdminDictItem(label: '男', value: '0'),
    AdminDictItem(label: '女', value: '1'),
    AdminDictItem(label: '未知', value: '2'),
  ];

  static const List<AdminDictItem> userNation = <AdminDictItem>[
    AdminDictItem(label: '汉族', value: '1'),
    AdminDictItem(label: '蒙古族', value: '2'),
    AdminDictItem(label: '回族', value: '3'),
    AdminDictItem(label: '藏族', value: '4'),
    AdminDictItem(label: '维吾尔族', value: '5'),
    AdminDictItem(label: '苗族', value: '6'),
    AdminDictItem(label: '彝族', value: '7'),
    AdminDictItem(label: '壮族', value: '8'),
    AdminDictItem(label: '布依族', value: '9'),
    AdminDictItem(label: '朝鲜族', value: '10'),
    AdminDictItem(label: '满族', value: '11'),
    AdminDictItem(label: '侗族', value: '12'),
    AdminDictItem(label: '瑶族', value: '13'),
    AdminDictItem(label: '白族', value: '14'),
    AdminDictItem(label: '土家族', value: '15'),
    AdminDictItem(label: '哈尼族', value: '16'),
    AdminDictItem(label: '哈萨克族', value: '17'),
    AdminDictItem(label: '傣族', value: '18'),
    AdminDictItem(label: '黎族', value: '19'),
    AdminDictItem(label: '傈僳族', value: '20'),
    AdminDictItem(label: '佤族', value: '21'),
    AdminDictItem(label: '畲族', value: '22'),
    AdminDictItem(label: '高山族', value: '23'),
    AdminDictItem(label: '拉祜族', value: '24'),
    AdminDictItem(label: '水族', value: '25'),
    AdminDictItem(label: '东乡族', value: '26'),
    AdminDictItem(label: '纳西族', value: '27'),
    AdminDictItem(label: '景颇族', value: '28'),
    AdminDictItem(label: '柯尔克孜族', value: '29'),
    AdminDictItem(label: '土族', value: '30'),
    AdminDictItem(label: '达斡尔族', value: '31'),
    AdminDictItem(label: '仫佬族', value: '32'),
    AdminDictItem(label: '羌族', value: '33'),
    AdminDictItem(label: '布朗族', value: '34'),
    AdminDictItem(label: '撒拉族', value: '35'),
    AdminDictItem(label: '毛南族', value: '36'),
    AdminDictItem(label: '仡佬族', value: '37'),
    AdminDictItem(label: '锡伯族', value: '38'),
    AdminDictItem(label: '阿昌族', value: '39'),
    AdminDictItem(label: '普米族', value: '40'),
    AdminDictItem(label: '塔吉克族', value: '41'),
    AdminDictItem(label: '怒族', value: '42'),
    AdminDictItem(label: '乌孜别克族', value: '43'),
    AdminDictItem(label: '俄罗斯族', value: '44'),
    AdminDictItem(label: '鄂温克族', value: '45'),
    AdminDictItem(label: '德昂族', value: '46'),
    AdminDictItem(label: '保安族', value: '47'),
    AdminDictItem(label: '裕固族', value: '48'),
    AdminDictItem(label: '京族', value: '49'),
    AdminDictItem(label: '塔塔尔族', value: '50'),
    AdminDictItem(label: '独龙族', value: '51'),
    AdminDictItem(label: '鄂伦春族', value: '52'),
    AdminDictItem(label: '赫哲族', value: '53'),
    AdminDictItem(label: '门巴族', value: '54'),
    AdminDictItem(label: '珞巴族', value: '55'),
    AdminDictItem(label: '基诺族', value: '56'),
  ];

  static const List<AdminDictItem> activityDegree = <AdminDictItem>[
    AdminDictItem(label: '校级', value: '1'),
    AdminDictItem(label: '院系级', value: '2'),
    AdminDictItem(label: '专业', value: '3'),
    AdminDictItem(label: '班级', value: '4'),
  ];

  static const List<AdminDictItem> signUpType = <AdminDictItem>[
    AdminDictItem(label: '不限', value: '0'),
    AdminDictItem(label: '个人', value: '1'),
    AdminDictItem(label: '团队', value: '2'),
  ];

  static const List<AdminDictItem> signUpAudit = <AdminDictItem>[
    AdminDictItem(label: '否', value: '0'),
    AdminDictItem(label: '是', value: '1'),
  ];

  static const List<AdminDictItem> checkinFlag = <AdminDictItem>[
    AdminDictItem(label: '无需考勤', value: '0'),
    AdminDictItem(label: '签到+签退', value: '1'),
    AdminDictItem(label: '签到', value: '2'),
    AdminDictItem(label: '签退', value: '3'),
  ];

  static const List<AdminDictItem> checkinType = <AdminDictItem>[
    AdminDictItem(label: '其他', value: '0'),
    AdminDictItem(label: '位置签到', value: '1'),
  ];

  static const List<AdminDictItem> taskFlag = <AdminDictItem>[
    AdminDictItem(label: '否', value: '0'),
    AdminDictItem(label: '是', value: '1'),
    AdminDictItem(label: '不限', value: '2'),
  ];

  static const List<AdminDictItem> limitBool = <AdminDictItem>[
    AdminDictItem(label: '不限制', value: '0'),
    AdminDictItem(label: '限制', value: '1'),
  ];

  static const List<AdminDictItem> limitSex = <AdminDictItem>[
    AdminDictItem(label: '不限', value: '0'),
    AdminDictItem(label: '男', value: '1'),
    AdminDictItem(label: '女', value: '2'),
  ];

  static const List<AdminDictItem> activityMemberIdentity = <AdminDictItem>[
    AdminDictItem(label: '普通成员', value: '0'),
    AdminDictItem(label: '管理员', value: '1'),
    AdminDictItem(label: '协管员', value: '2'),
  ];

  static const Map<String, List<AdminDictItem>> fixed =
      <String, List<AdminDictItem>>{
        'sys_user_sex': sysUserSex,
        'user_nation': userNation,
        'activity_degree': activityDegree,
        'sign_up_type': signUpType,
        'sign_up_audit': signUpAudit,
        'checkin_flag': checkinFlag,
        'checkin_type': checkinType,
        'task_flag': taskFlag,
        'limit_organization': limitBool,
        'limit_department': limitBool,
        'limit_grade': limitBool,
        'limit_school': limitBool,
        'limit_sex': limitSex,
        'activity_member_identity': activityMemberIdentity,
      };

  static List<AdminDictItem>? fixedOf(String type) => fixed[type];
}
