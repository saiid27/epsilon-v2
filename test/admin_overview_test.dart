import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:epsilon/main.dart';

void main() {
  SharedPreferences.setMockInitialValues({});
  final store = SchoolStore(backendEnabled: false);
  final now = DateTime.now().toUtc();
  String ago(int days) => now.subtract(Duration(days: days)).toIso8601String();
  final data = <String, List<Map<String, dynamic>>>{
    'subjects': [
      {'id': 's1', 'name': 'Algèbre'},
    ],
    'students': [
      {'id': 'u1', 'name': 'أحمد', 'phone': '22000001', 'created_at': ago(2)},
      {'id': 'u2', 'name': 'سارة', 'phone': '22000002', 'created_at': ago(40)},
    ],
    'subs': [
      {'student_id': 'u1', 'subject_id': 's1', 'status': 'active', 'amount': 500, 'reviewed_at': ago(0), 'expires_at': ago(-20)},
      {'student_id': 'u2', 'subject_id': 's1', 'status': 'active', 'amount': 500, 'reviewed_at': ago(40), 'expires_at': ago(10)},
    ],
    'group_subs': [
      {'student_id': 'u1', 'group_id': 'g1', 'status': 'active', 'amount': 300, 'reviewed_at': ago(1), 'expires_at': ago(-10)},
    ],
    'groups': [
      {'id': 'g1', 'name': 'مجموعة الجبر', 'subject_id': 's1'},
    ],
    'center_students': [
      {'id': 'c1', 'name': 'محمد', 'phone': '33', 'total_due': 3000, 'created_at': ago(3)},
    ],
    'center_payments': [
      {'student_id': 'c1', 'amount': 1000, 'paid_at': ago(0), 'renews_until': ago(-20)},
    ],
    'expenses': [
      {'label': 'كهرباء', 'amount': 400, 'spent_at': ago(0)},
    ],
  };
  List<Map<String, dynamic>> rows(String k) => data[k] ?? const [];

  for (final size in [const Size(1400, 1000), const Size(390, 1600)]) {
    testWidgets('overview lays out at ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        StoreScope(
          notifier: store,
          child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: AdminOverview(
                  rows: rows,
                  wide: size.width > 900,
                  onAddExpense: () {},
                ),
              ),
            ),
          ),
        ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('3'), findsWidgets); // 2 remote + 1 center
      expect(find.text('2'), findsWidgets); // late: u2 expired, c1 owes
      await tester.tap(find.text('متأخرون في الدفع').first);
      await tester.pumpAndSettle();
      expect(find.text('سارة'), findsOneWidget);
      expect(find.text('محمد'), findsOneWidget);
      await tester.tap(find.text('محمد'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2,000'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
