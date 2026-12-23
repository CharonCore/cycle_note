// lib/features/reminders/services/period_reminder_scheduler.dart
//
// 经期预测与漏记提醒的纯函数调度器。
//
// 规则：
//   1) 经期前提醒：在预测下次经期开始日前 3 天，连续每天 09:00 发送通知；
//   2) 超期漏记提醒：若超出系统推测的本次经期最后一天仍无新经期记录，
//      在次日 09:00（若已超期则在下一个 09:00）通知提示用户是否漏记。
//
// 与 reminder_scheduler.dart 一样保持纯 Dart、无平台插件依赖，便于单测。

import '../../period/services/period_prediction_service.dart';

/// 经期相关通知的固定触发时刻（09:00）。
const int kPeriodReminderHour = 9;
const int kPeriodReminderMinute = 0;

/// 经期前连续提醒天数。
const int kPrePeriodReminderDays = 3;

/// 通知 ID（与每日提醒 1001 错开，互不覆盖）。
const int kPrePeriodNotificationBaseId = 2001; // 2001, 2002, 2003
const int kOverdueNotificationId = 2004;

enum PeriodReminderKind {
  prePeriod,
  overdue,
}

class ScheduledPeriodReminder {
  const ScheduledPeriodReminder({
    required this.id,
    required this.kind,
    required this.scheduledAt,
    required this.title,
    required this.body,
  });

  final int id;
  final PeriodReminderKind kind;
  final DateTime scheduledAt;
  final String title;
  final String body;
}

/// 根据历史周期与当前时间，计算需要注册的经期提醒列表。
///
/// 历史完整周期不足（预测返回 null）时返回空列表。
/// 只返回严格晚于 [now] 的触发时刻。
List<ScheduledPeriodReminder> planPeriodReminders(
  List<CycleInput> cycles, {
  required DateTime now,
  PeriodPredictionService predictor = const PeriodPredictionService(),
}) {
  if (cycles.isEmpty) return const <ScheduledPeriodReminder>[];

  final sorted = [...cycles]..sort((a, b) => a.start.compareTo(b.start));
  final lastStart = _dateOnly(sorted.last.start);

  // 用 lastStart 作为参考日，拿到「紧接在最近一次已记录周期之后」的原始预测，
  // 避免 predict(today: now) 在超期后自动顺延导致漏检超期状态。
  final unshifted = predictor.predict(sorted, today: lastStart);
  if (unshifted == null) return const <ScheduledPeriodReminder>[];

  final unshiftedStart = _dateOnly(unshifted.periodStart);
  final unshiftedEnd = _dateOnly(unshifted.periodEnd);

  final rolled = predictor.predict(sorted, today: now);
  final prePeriodTargetStart =
      rolled != null ? _dateOnly(rolled.periodStart) : unshiftedStart;

  final result = <ScheduledPeriodReminder>[];

  // 1) 经期前三天每天 09:00 提醒
  for (var i = 0; i < kPrePeriodReminderDays; i++) {
    final daysBefore = kPrePeriodReminderDays - i; // 3, 2, 1
    final day = prePeriodTargetStart.subtract(Duration(days: daysBefore));
    final trigger = DateTime(
      day.year,
      day.month,
      day.day,
      kPeriodReminderHour,
      kPeriodReminderMinute,
    );
    if (!trigger.isAfter(now)) continue;

    final body = daysBefore == 1
        ? '预计明天可能开始经期，记得提前做好准备。'
        : '预计还有 $daysBefore 天进入经期，记得提前做好准备。';

    result.add(ScheduledPeriodReminder(
      id: kPrePeriodNotificationBaseId + i,
      kind: PeriodReminderKind.prePeriod,
      scheduledAt: trigger,
      title: '经期即将来临',
      body: body,
    ));
  }

  // 2) 超出系统推测的经期最后一天仍未录入新经期 → 提示是否漏记
  final firstOverdueDay = unshiftedEnd.add(const Duration(days: 1));
  final firstOverdueTrigger = DateTime(
    firstOverdueDay.year,
    firstOverdueDay.month,
    firstOverdueDay.day,
    kPeriodReminderHour,
    kPeriodReminderMinute,
  );

  final DateTime overdueTrigger;
  if (firstOverdueTrigger.isAfter(now)) {
    overdueTrigger = firstOverdueTrigger;
  } else {
    // 已经超过预计最后一天次日 09:00 且仍无新录入 → 安排在下一个 09:00
    final todayAtNine = DateTime(
      now.year,
      now.month,
      now.day,
      kPeriodReminderHour,
      kPeriodReminderMinute,
    );
    overdueTrigger = todayAtNine.isAfter(now)
        ? todayAtNine
        : todayAtNine.add(const Duration(days: 1));
  }

  result.add(ScheduledPeriodReminder(
    id: kOverdueNotificationId,
    kind: PeriodReminderKind.overdue,
    scheduledAt: overdueTrigger,
    title: '是否漏记了经期？',
    body: '已超过系统推测的本次经期最后一天，仍未看到新的经期记录，如有遗漏请记得补记。',
  ));

  return result;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
