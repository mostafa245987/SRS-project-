import 'package:drivecare/api/api_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the app points at the hosted Railway API by default', () {
    expect(
      ApiConfig.baseUrl,
      'https://api-production-7d6dbdc2.up.railway.app',
    );
    expect(ApiConfig.isLocal, isFalse);
    expect(ApiConfig.connectionLabel, 'api-production-7d6dbdc2.up.railway.app');
  });
}
