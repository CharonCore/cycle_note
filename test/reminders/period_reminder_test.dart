// test/reminders/period_reminder_test.dart
//
// 经期前三天提醒 + 超期漏记提醒：纯函数调度与偏好持久化单测。

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_note/features/period/services/period_prediction_service.dart';
import 'package:cycle_note/features/reminders/services/period_reminder_scheduler.dart';
import 'package:cycle_note/features/reminders/services/reminder_service.dart';

DateTime d(int y, int m, int day, [int h = 0, int min = 0]) =>
    DateTime(y, m, day, h, min);

void main() {
  // 两个完整 28 天周期、经期 5 天：
  // 2026-10-06（28天）→ 2026-11-03（28天）→ 2026-12-01（最近一次开始）
  // 预测下一次经期：2026-12-29 ~ 2027-01-02（5天）
  // 经期前三天 09:00：12-26, 12-27, 12-28
  // 超期次日 09:00：2027-01-03 09:00
  final regularCycles = <CycleInput>[
    CycleInput(start: d(2026, 10, 6), cycleLength: 28, periodLength: 5),
    CycleInput(start: d(2026, 11, 3), cycleLength: 28, periodLength: 5),
    CycleInput(start: d(2026, 12, 1), periodLength: 5),
  ];

  group('planPeriodReminders', () {
    test('无历史数据或不足 2 个完整周期时返回空列表', () {
      expect(planPeriodReminders(const [], now: d(2026, 12, 20, 8)), isEmpty);
      expect(
        planPeriodReminders(
          [CycleInput(start: d(2026, 12, 1), periodLength: 5)],
          now: d(2026, 12, 20, 8),
        ),
        isEmpty,
      );
    });

    test('正常周期：生成前三天每天 09:00 + 预计结束次日 09:00 超期提醒', () {
      final plan = planPeriodReminders(
        regularCycles,
        now: d(2026, 12, 20, 12),
      );

      final pre = plan
          .where((e) => e.kind == PeriodReminderKind.prePeriod)
          .toList();
      final overdue =
          plan.where((e) => e.kind == PeriodReminderKind.overdue).toList();

      expect(pre.length, 3);
      expect(pre.map((e) => e.scheduledAt).toList(), [
        d(2026, 12, 26, 9, 0),
        d(2026, 12, 27, 9, 0),
        d(2026, 12, 28, 9, 0),
      ]);
      expect(pre.map((e) => e.id).toList(), [2001, 2002, 2003]);

      expect(overdue.length, 1);
      expect(overdue.single.id, kOverdueNotificationId);
      expect(overdue.single.scheduledAt, d(2027, 1, 3, 9, 0));
      expect(overdue.single.title, contains('漏记'));
    });

    test('已进入经期前 2 天 10:00 → 仅保留未来几天与超期提醒', () {
      final plan = planPeriodReminders(
        regularCycles,
        now: d(2026, 12, 27, 10),
      );

      final pre = plan
          .where((e) => e.kind == PeriodReminderKind.prePeriod)
          .toList();
      final overdue =
          plan.where((e) => e.kind == PeriodReminderKind.overdue).toList();

      expect(pre.map((e) => e.scheduledAt).toList(), [d(2026, 12, 28, 9, 0)]);
      expect(overdue.single.scheduledAt, d(2027, 1, 3, 9, 0));
    });

    test('处于预测经期内（12-30）且未记录新经期 → 不再排前三天，保留超期提醒', () {
      final plan = planPeriodReminders(
        regularCycles,
        now: d(2026, 12, 30, 10),
      );

      final overdue =
          plan.where((e) => e.kind == PeriodReminderKind.overdue).toList();
      expect(overdue.length, 1);
      expect(overdue.single.scheduledAt, d(2027, 1, 3, 9, 0));
    });

    test('已超期（1 月 5 日 08:00，尚未录入新经期）→ 安排今天 09:00 漏记提醒', () {
      final plan = planPeriodReminders(
        regularCycles,
        now: d(2027, 1, 5, 8, 0),
      );

      final overdue =
          plan.where((e) => e.kind == PeriodReminderKind.overdue).toList();
      expect(overdue.length, 1);
      expect(overdue.single.scheduledAt, d(2027, 1, 5, 9, 0));
    });

    test('已超期（1 月 5 日 14:00，过完今天 09:00）→ 安排明天 09:00 漏记提醒', () {
      final plan = planPeriodReminders(
        regularCycles,
        now: d(2027, 1, 5, 14, 0),
      );

      final overdue =
          plan.where((e) => e.kind == PeriodReminderKind.overdue).toList();
      expect(overdue.length, 1);
      expect(overdue.single.scheduledAt, d(2027, 1, 6, 9, 0));
    });

    test('用户如期录入新经期（12-29）→ 预测与超期提醒整体顺延到下个周期', () {
      final updatedCycles = [
        CycleInput(start: d(2026, 10, 6), cycleLength: 28, periodLength: 5),
        CycleInput(start: d(2026, 11, 3), cycleLength: 28, periodLength: 5),
        CycleInput(start: d(2026, 12, 1), cycleLength: 28, periodLength: 5),
        CycleInput(start: d(2026, 12, 29), periodLength: 5),
      ];

      final plan = planPeriodReminders(
        updatedCycles,
        now: d(2026, 12, 29, 10),
      );

      // 下一次预测：2027-01-26 ~ 2027-01-30
      final pre = plan
          .where((e) => e.kind == PeriodReminderKind.prePeriod)
          .toList();
      final overdue =
          plan.where((e) => e.kind == PeriodReminderKind.overdue).toList();

      expect(pre.map((e) => e.scheduledAt).toList(), [
        d(2027, 1, 23, 9, 0),
        d(2027, 1, 24, 9, 0),
        d(2027, 1, 25, 9, 0),
      ]);
      expect(overdue.single.scheduledAt, d(2027, 1, 31, 9, 0));
    });
  });

  group('PeriodReminderSettingsStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('默认开启，支持关闭与再开启', () async {
      const store = PeriodReminderSettingsStore();
      expect(await store.isEnabled(), isTrue);

      await store.setEnabled(false);
      expect(await store.isEnabled(), isFalse);

      await store.setEnabled(true);
      expect(await store.isEnabled(), isTrue);
    });
  });
}
