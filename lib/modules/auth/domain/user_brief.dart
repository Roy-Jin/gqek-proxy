/// Token-free profile used across the app.
class UserBrief {
  const UserBrief({
    this.userId = '',
    this.userName = '',
    this.nickName = '',
    this.schoolName = '',
    this.schoolId = '',
    this.avatar = '',
    this.className = '',
    this.userType = '',
    this.orgName = '',
    this.orgId = '',
    this.deptId = '',
    this.phone = '',
    this.roles = const <String>[],
    this.permissions = const <String>[],
  });

  final String userId;
  final String userName;
  final String nickName;
  final String schoolName;
  final String schoolId;
  final String avatar;
  final String className;
  final String userType;
  final String orgName;
  final String orgId;
  final String deptId;
  final String phone;
  final List<String> roles;
  final List<String> permissions;

  static UserBrief fromInfo(Map<String, dynamic> info) {
    final Map<String, dynamic> data =
        (info['data'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    final Map<String, dynamic> raw =
        (data['user'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    final List<String> topRoles = _readRoles(info['roles']);
    final List<String> userRoles = _readRoles(raw['roles']);
    final List<String> topPermissions = _readRoles(info['permissions']);
    final List<String> dataPermissions = _readRoles(data['permissions']);
    final String phone = _readString(raw['phonenumber']);
    return UserBrief(
      userId: _readString(raw['userId']),
      userName: _readString(raw['userName']),
      nickName: _readString(raw['nickName']),
      schoolName: _readString(raw['schoolName']),
      schoolId: _readString(raw['schoolId']),
      avatar: _readString(raw['avatar']),
      className: _readString(raw['className']),
      userType: _readString(raw['userType']),
      orgName: _readString(raw['orgName']),
      orgId: _readString(raw['orgId']),
      deptId: _readString(raw['deptId']),
      phone: phone.isNotEmpty ? phone : _readString(raw['phone']),
      roles: topRoles.isNotEmpty ? topRoles : userRoles,
      permissions: topPermissions.isNotEmpty
          ? topPermissions
          : dataPermissions,
    );
  }

  factory UserBrief.fromJson(Map<String, dynamic> json) {
    return UserBrief(
      userId: _readString(json['userId']),
      userName: _readString(json['userName']),
      nickName: _readString(json['nickName']),
      schoolName: _readString(json['schoolName']),
      schoolId: _readString(json['schoolId']),
      avatar: _readString(json['avatar']),
      className: _readString(json['className']),
      userType: _readString(json['userType']),
      orgName: _readString(json['orgName']),
      orgId: _readString(json['orgId']),
      deptId: _readString(json['deptId']),
      phone: _readString(json['phone']),
      roles: _readRoles(json['roles']),
      permissions: _readRoles(json['permissions']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'userId': userId,
    'userName': userName,
    'nickName': nickName,
    'schoolName': schoolName,
    'schoolId': schoolId,
    'avatar': avatar,
    'className': className,
    'userType': userType,
    'orgName': orgName,
    'orgId': orgId,
    'deptId': deptId,
    'phone': phone,
    'roles': roles,
    'permissions': permissions,
  };

  static String _readString(Object? value) {
    if (value is String) return value;
    if (value is num) return value.toString();
    return '';
  }

  static List<String> _readRoles(Object? value) {
    if (value is! List) return const <String>[];
    return value.whereType<String>().toList(growable: false);
  }
}
