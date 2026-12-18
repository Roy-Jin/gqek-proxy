import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_result.dart';
import '../../../core/utils/json_read.dart';
import '../domain/school_option.dart';
import '../domain/user_brief.dart';
import '../domain/user_scope.dart';

class CaptchaData {
  const CaptchaData({required this.image, required this.uuid});

  final String image;
  final String uuid;
}

class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  Future<CaptchaData> getCaptchaImage() async {
    final ApiResult result = await _client.get(
      '/captchaImage',
      isToken: false,
      timeout: 20000,
    );
    if (result.code != 200) {
      throw ApiException(
        result.message.isNotEmpty ? result.message : '验证码接口返回 ${result.code}',
      );
    }
    final Map<String, dynamic> data =
        (result.map?['data'] as Map?)?.cast<String, dynamic>() ??
        <String, dynamic>{};
    return CaptchaData(
      image: 'data:image/gif;base64,${data['img'] ?? ''}',
      uuid: '${data['uuid'] ?? ''}',
    );
  }

  Future<List<SchoolOption>> listSchoolsForLogin() async {
    final ApiResult result = await _client.get(
      '/system/school/listForLogin',
      params: <String, Object?>{'status': '0'},
      isToken: false,
    );
    if (result.code != 200) {
      throw ApiException(
        result.message.isNotEmpty
            ? result.message
            : '学校列表获取失败（${result.code ?? '未知'}）',
      );
    }
    final List<SchoolOption> schools = jsonMapList(result.payload)
        .map(SchoolOption.fromJson)
        .where(
          (SchoolOption school) =>
              school.schoolId.isNotEmpty && school.schoolName.isNotEmpty,
        )
        .toList();
    schools.sort((SchoolOption a, SchoolOption b) {
      final int bySort = a.sort.compareTo(b.sort);
      if (bySort != 0) return bySort;
      return a.schoolId.compareTo(b.schoolId);
    });
    return List<SchoolOption>.unmodifiable(schools);
  }

  /// Key order matches the Vue3 request body so the signature input stays identical.
  Future<String> login({
    required String username,
    required String password,
    required String code,
    required String uuid,
    required String schoolId,
  }) async {
    final ApiResult result = await _client.post(
      '/app/login',
      data: <String, Object?>{
        'username': username,
        'password': password,
        'code': code,
        'uuid': uuid,
        'schoolId': schoolId,
      },
      isToken: false,
    );
    if (result.code != 200) {
      throw ApiException(
        result.message.isNotEmpty ? result.message : '登录失败（${result.code}）',
      );
    }
    final Map<String, dynamic> data =
        (result.map?['data'] as Map?)?.cast<String, dynamic>() ??
        <String, dynamic>{};
    return '${data['token'] ?? ''}';
  }

  Future<UserBrief> getInfo({String? token}) async {
    final ApiResult result = await _client.get('/getInfo', token: token);
    if (result.code != 200) {
      throw ApiException(
        result.message.isNotEmpty ? result.message : '用户信息获取失败（${result.code}）',
        status: result.status,
      );
    }
    return UserBrief.fromInfo(result.map ?? <String, dynamic>{});
  }

  /// Reads the account's membership scope. Team membership of any level
  /// qualifies; an organisation only counts when the user is an administrator
  /// (identity 1) or its leader (identity 2).
  Future<UserScope> fetchScope({
    required String userId,
    required String schoolId,
    String? token,
  }) async {
    final List<ApiResult> results = await Future.wait<ApiResult>(
      <Future<ApiResult>>[
        _client.get(
          '/system/team/list',
          params: <String, Object?>{'pageSize': 1, 'pageNum': 1},
          token: token,
        ),
        _client.get(
          '/system/deptApply/list',
          params: <String, Object?>{
            // Every organisation is needed to find one with admin rights.
            'pageSize': 9999,
            'pageNum': 1,
            'schoolId': schoolId.isNotEmpty
                ? schoolId
                : AppConfig.defaultSchoolId,
            'userId': userId,
            'operType': '6',
            'status': '1',
          },
          token: token,
        ),
      ],
    );
    results[0].ensureSuccess();
    results[1].ensureSuccess();
    return UserScope(
      hasTeam: _items(results[0]).isNotEmpty,
      hasOrg: _items(results[1]).any(_isOrgAdmin),
    );
  }

  /// Accepts both a plain list payload and the paged `rows` envelope.
  static List<Map<String, dynamic>> _items(ApiResult result) {
    final Object? payload = result.payload;
    if (payload is List) {
      return payload
          .whereType<Map>()
          .map((Map item) => item.cast<String, dynamic>())
          .toList(growable: false);
    }
    return result.rows;
  }

  static bool _isOrgAdmin(Map<String, dynamic> org) {
    final int identity = jsonInt(org['identity']);
    return identity == 1 || identity == 2;
  }

  Future<void> logout({String? token}) => _client.post('/logout', token: token);
}
