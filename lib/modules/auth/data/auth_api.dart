import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_result.dart';
import '../domain/user_brief.dart';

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

  Future<void> logout() => _client.post('/logout');
}
