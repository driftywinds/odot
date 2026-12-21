import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/api_exception.dart';
import 'package:odot/src/api/cookie_jar.dart';
import 'package:odot/src/auth/auth_service.dart';
import 'package:odot/src/data/failure_meter.dart';

void main() {
  const auth = AuthService();
  test(
    'workspace token cannot replace the credential even if me would succeed',
    () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        baseUrl: Uri.parse('https://test.invalid'),
        jar: CookieJar(),
        token: 'existing',
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response('{"user":{"id":"u1"}}', 200);
        }),
      );
      addTearDown(client.close);
      await expectLater(
        auth.withToken(client, '  otw_example  '),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'token_restricted')
              .having(
                (e) => e.message,
                'message',
                isNot(contains('otw_example')),
              ),
        ),
      );
      expect(client.token, 'existing');
      expect(requests, isEmpty);
      final signed = await auth.withToken(client, ' ot_full ');
      expect(signed.userId, 'u1');
      expect(requests.single.url.path, '/api/v1/me');
      expect(requests.single.headers['Authorization'], 'Bearer ot_full');
    },
  );

  test(
    'a restored restricted token gets actionable sync feedback immediately',
    () {
      final meter = FailureMeter();
      expect(
        meter.add(const ApiException(403, 'token_restricted', 'forbidden')),
        contains('account sync'),
      );
      expect(
        meter.add(const ApiException(403, 'insufficient_scope', 'read only')),
        'read only',
      );
    },
  );
}
