import 'package:flutter_test/flutter_test.dart';
import 'package:trailguide_app/main.dart';

void main() {
  testWidgets('TrailGuideApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const TrailGuideApp());
    expect(find.text('T R A I L G U I D E'), findsOneWidget);
  });
}
