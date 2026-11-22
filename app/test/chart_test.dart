import 'package:bodytmi_app/src/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bar chart axes use round steps from zero', () {
    expect(niceAxis(9412), (2000.0, 10000.0));
    expect(niceAxis(12000), (5000.0, 15000.0));
    expect(niceAxis(4100), (1000.0, 5000.0));
    expect(niceAxis(23000), (5000.0, 25000.0));
    expect(niceAxis(7), (2.0, 8.0));
    expect(niceAxis(0), (1.0, 1.0));
  });
}
