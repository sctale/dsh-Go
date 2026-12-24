import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('GlassBlurScope suspends backdrop sampling for the glass below it', (tester) async {
    final suspended = ValueNotifier<bool>(false);
    addTearDown(suspended.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: suspended,
              builder: (context, off, _) => GlassBlurScope(
                suspended: off,
                child: const GlassSurface(tier: GlassTier.chrome, circle: true, child: SizedBox.square(dimension: 44)),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    suspended.value = true;
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNothing);
    suspended.value = false;
    await tester.pump();
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
