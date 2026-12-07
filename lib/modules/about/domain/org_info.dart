import '../../../core/utils/json_read.dart';

/// An organisation the signed-in user belongs to.
class OrgInfo {
  const OrgInfo({
    this.deptId = '',
    this.deptName = '',
    this.avatarUrl = '',
    this.identity = 0,
    this.identityName = '',
  });

  final String deptId;
  final String deptName;
  final String avatarUrl;

  /// 2 means the user leads the organisation, 1 means administrator.
  final int identity;
  final String identityName;

  factory OrgInfo.fromJson(Map<String, dynamic> json) {
    return OrgInfo(
      deptId: jsonText(json['deptId']),
      deptName: jsonText(json['deptName']),
      avatarUrl: jsonText(json['avatarUrl']),
      identity: jsonInt(json['identity']),
      identityName: jsonText(json['identityName']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'deptId': deptId,
    'deptName': deptName,
    'avatarUrl': avatarUrl,
    'identity': identity,
    'identityName': identityName,
  };
}
