import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/core/breakpoints.dart';

void main() {
  test('los cortes de 600 y 1100 dp separan las tres clases', () {
    expect(windowClassFor(0), WindowClass.compact);
    expect(windowClassFor(360), WindowClass.compact);
    expect(windowClassFor(599), WindowClass.compact);
    expect(windowClassFor(599.9), WindowClass.compact);
    expect(windowClassFor(600), WindowClass.medium);
    expect(windowClassFor(900), WindowClass.medium);
    expect(windowClassFor(1099), WindowClass.medium);
    expect(windowClassFor(1099.9), WindowClass.medium);
    expect(windowClassFor(1100), WindowClass.expanded);
    expect(windowClassFor(1280), WindowClass.expanded);
  });
}
