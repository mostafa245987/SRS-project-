import 'package:car_maintenance_app/src/storage/api_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('debug retains the local API and accepts a remote HTTPS origin', () {
    expect(ApiConfig.baseUrl, 'http://127.0.0.1:3000');
    expect(
      ApiConfig.validateOrigin('https://demo.example.invalid/', debug: true),
      'https://demo.example.invalid',
    );
  });

  test('remote API requires HTTPS and a clean origin', () {
    expect(
      ApiConfig.validateOrigin(
        'https://demo.example.invalid:8443',
        debug: false,
      ),
      'https://demo.example.invalid:8443',
    );
    for (final origin in [
      '',
      'HTTP://demo.example.invalid',
      'http://127.0.0.1:3000',
      'ftp://example.invalid',
      'https://',
      'https://user@example.invalid',
      'https://example.invalid/api/v1',
      'https://example.invalid?foo=1',
      'https://example.invalid#fragment',
      'https://example.invalid:65536',
    ]) {
      expect(
        () => ApiConfig.validateOrigin(origin, debug: false),
        throwsStateError,
      );
    }
  });
}
