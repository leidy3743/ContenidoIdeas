// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:contenido/main.dart';

void main() {
  testWidgets('App shows auth screen', (WidgetTester tester) async {
    // Build the MujerCrea app and trigger a frame.
    await tester.pumpWidget(const MujerCreaApp());

    // Expect to see login/auth UI elements.
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('¿No tienes cuenta? Regístrate'), findsOneWidget);
  });
}
