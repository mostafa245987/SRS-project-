import 'dart:convert';

import 'package:drivecare/api/drivecare_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _origin = 'http://127.0.0.1:3000';

http.Response _loginOk() => http.Response(
  jsonEncode({
    'token': 'jwt-token',
    'user': {'userId': 4, 'username': 'advisor1', 'role': 'SERVICE_ADVISOR'},
  }),
  200,
);

Future<DriveCareApi> _signedIn(
  Future<http.Response> Function(http.Request request) handler,
) async {
  final api = DriveCareApi(
    baseUrl: _origin,
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') return _loginOk();
      return handler(request);
    }),
  );
  await api.login(username: 'advisor1', password: 'secret12');
  return api;
}

void main() {
  test('the parts list parses stock and the low stock flag', () async {
    final api = await _signedIn(
      (request) async => http.Response(
        jsonEncode({
          'parts': [
            {
              'partId': 1,
              'partNumber': 'BRK-PAD-001',
              'name': 'Front brake pad set',
              'quantityInStock': 2,
              'reorderLevel': 5,
              'unitPrice': '1450.00',
            },
            {
              'partId': 2,
              'partNumber': 'OIL-FLT-114',
              'name': 'Oil filter',
              'quantityInStock': 24,
              'reorderLevel': 6,
            },
          ],
        }),
        200,
      ),
    );

    final parts = await api.partsCatalog();

    expect(parts, hasLength(2));
    expect(parts.first.name, 'Front brake pad set');
    expect(parts.first.unitPrice, '1450.00');
    expect(parts.first.isLowStock, isTrue);
    expect(parts.last.isLowStock, isFalse);
  });

  test('the admin adds a part through the admin route', () async {
    late Uri path;
    late Map<String, dynamic> body;
    final api = await _signedIn((request) async {
      path = request.url;
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'part': {
            'partId': 9,
            'partNumber': 'BAT-70A',
            'name': 'Battery 70 Ah',
            'unitPrice': '3200.00',
            'quantityInStock': 4,
            'reorderLevel': 2,
          },
        }),
        201,
      );
    });

    final part = await api.createPart(
      partNumber: ' BAT-70A ',
      name: 'Battery 70 Ah',
      unitPrice: '3200.00',
      reorderLevel: 2,
      quantityInStock: 4,
    );

    expect(path.path, '/api/v1/admin/parts');
    expect(body['partNumber'], 'BAT-70A');
    expect(body['quantityInStock'], 4);
    expect(part.partId, 9);
    expect(part.isLowStock, isFalse);
  });

  test('the advisor restocks a part', () async {
    late Uri path;
    late Map<String, dynamic> body;
    final api = await _signedIn((request) async {
      path = request.url;
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'part': {
            'partId': 1,
            'partNumber': 'BRK-PAD-001',
            'name': 'Front brake pad set',
            'quantityInStock': 12,
            'reorderLevel': 5,
          },
        }),
        200,
      );
    });

    final part = await api.restockPart(partId: 1, quantity: 10);

    expect(path.path, '/api/v1/advisor/parts/1/restock');
    expect(body['quantity'], 10);
    expect(part.quantityInStock, 12);
  });

  test('the technician requests a part on an order', () async {
    late Uri path;
    late Map<String, dynamic> body;
    final api = await _signedIn((request) async {
      path = request.url;
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'partUsageId': 3}), 201);
    });

    await api.requestPart(
      serviceOrderId: 142,
      partId: 1,
      quantity: 2,
      notes: 'Front axle',
    );

    expect(path.path, '/api/v1/service-orders/142/parts');
    expect(body['partId'], 1);
    expect(body['quantityRequested'], 2);
    expect(body['notes'], 'Front axle');
  });

  test('order parts parse the status and quantities', () async {
    final api = await _signedIn(
      (request) async => http.Response(
        jsonEncode({
          'serviceOrderId': 142,
          'orderStatus': 'IN_SERVICE',
          'parts': [
            {
              'partUsageId': 3,
              'partId': 1,
              'partNumber': 'BRK-PAD-001',
              'partName': 'Front brake pad set',
              'quantityRequested': 2,
              'quantityUsed': 0,
              'status': 'UNAVAILABLE',
              'currentStock': 0,
            },
          ],
        }),
        200,
      ),
    );

    final parts = await api.orderParts(142);

    expect(parts, hasLength(1));
    expect(parts.single.partName, 'Front brake pad set');
    expect(parts.single.quantityRequested, 2);
    expect(parts.single.isWaiting, isTrue);
  });
}
