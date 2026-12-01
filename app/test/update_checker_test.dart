import 'package:flutter_test/flutter_test.dart';
import 'package:genrl_downloader/services/update_checker.dart';

void main() {
  test('isNewerVersion compares semantic versions accurately', () {
    expect(isNewerVersion('v2.5.3', 'v2.5.2'), isTrue);
    expect(isNewerVersion('2.6.0', 'v2.5.2'), isTrue);
    expect(isNewerVersion('v3.0.0', 'v2.9.9'), isTrue);
    expect(isNewerVersion('v2.5.2', 'v2.5.2'), isFalse);
    expect(isNewerVersion('v2.5.1', 'v2.5.2'), isFalse);
    expect(isNewerVersion('v2.5.2+1', 'v2.5.2'), isFalse);
  });
}
