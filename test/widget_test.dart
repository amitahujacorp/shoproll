import 'package:flutter_test/flutter_test.dart';
import 'package:shoproll/main.dart';

void main() {
  testWidgets('ShopRoll skeleton renders health check title', (tester) async {
    await tester.pumpWidget(const ShopRollApp());
    expect(find.text('ShopRoll'), findsOneWidget);
  });
}
