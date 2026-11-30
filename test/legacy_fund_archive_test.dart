import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled legacy fund archive is valid and contains all members', () async {
    final parts = await Future.wait([
      rootBundle.loadString('assets/data/fund_data.b64'),
      rootBundle.loadString('assets/data/fund_data.b64.part1b'),
      rootBundle.loadString('assets/data/fund_data.b64.part2'),
      rootBundle.loadString('assets/data/fund_data.b64.part3'),
      rootBundle.loadString('assets/data/fund_data.b64.part4'),
    ]);
    final compressed = base64Decode(parts.join().trim());
    final jsonText = utf8.decode(gzip.decode(compressed));
    final package = jsonDecode(jsonText) as Map<String, dynamic>;
    expect(package['members'], isA<List<dynamic>>());
    expect((package['members'] as List).length, 60);
    expect((package['groups'] as List).length, 4);
    expect((package['guarantees'] as List).length, 15);
    expect((package['donations'] as List).length, 3);
    expect((package['grantHistory'] as List).length, 1);
    expect(package['mult'], 1000);
  });
}
