import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/screens/control_panel/widgets/control_panel_info_item.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/providers/control_panel/control_active_tasks_provider.dart';
import 'package:kinos/screens/control_panel/widgets/control_panel_card.dart';
import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/util/duration_extensions.dart';
import 'package:kinos/util/extensions/day_of_week_extensions.dart';
import 'package:kinos/util/extensions/task_trigger_type_extensions.dart';
import 'package:kinos/util/humanize_duration.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/string_extensions.dart';
import 'package:kinos/widgets/shared/enum_selection.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

@RoutePage()
class ControlActiveTasksPage extends ConsumerWidget {
  const ControlActiveTasksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTasks = ref.watch(controlActiveTasksProvider);
    final groupedTasks = activeTasks.groupListsBy((task) => task.category ?? "Uncategorized");


    return SettingsScaffold(
      label: context.localized.plannedTasks,
      itemSpacing: 12,
      items: [
        ...groupedTasks.entries.sorted((a, b) => a.key.compareTo(b.key)).map(
              (entry) => ControlPanelCard(
                flush: true,
                title: entry.key,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: entry.value.sorted((a, b) => a.name?.compareTo(b.name ?? "") ?? 0).map(
                    (e) {
                      final running = e.state == TaskState.running;
                      final last = e.lastExecutionResult;
                      final start = last?.startTimeUtc ?? DateTime.now();
                      final took = (last?.endTimeUtc ?? DateTime.now()).difference(start);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SettingRow(
                            label: e.name ?? "",
                            hint: last == null
                                ? null
                                : context.localized.lastRunTaking(
                                    start.timeAgo(context) ?? "",
                                    took.inMinutes < 1
                                        ? context.localized.lessThenAMinute.toLowerCase()
                                        : took.humanize ?? ""),
                            value: running ? "${e.currentProgressPercentage?.toStringAsFixed(0) ?? "0"} %" : null,
                            onTap: () => showKinosWindow<void>(
                              context,
                              builder: (context) => _TimerSettings(taskId: e.id ?? ""),
                            ),
                          ),
                          if (running)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                              child: ControlMeter(
                                  value: e.currentProgressPercentage == null
                                      ? null
                                      : e.currentProgressPercentage! / 100),
                            ),
                        ],
                      );
                    },
                  ).toList(),
                ),
              ),
            )
      ],
    );
  }
}

class _TimerSettings extends ConsumerWidget {
  final String taskId;
  const _TimerSettings({
    required this.taskId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final task = ref.watch(controlActiveTasksProvider).firstWhere((element) => element.id == taskId);
    final triggers = task.triggers ?? [];
    final notifier = ref.read(controlActiveTasksProvider.notifier);
    final running = task.state == TaskState.running;
    return KinosWindow(
      title: task.name ?? "",
      kind: task.description,
      width: AppPanel.width,
      scrolls: true,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.close),
        ),
        FilledButton(
          onPressed: switch (task.state) {
            TaskState.running => () => notifier.stopTask(taskId: taskId),
            TaskState.idle => () => notifier.startTask(taskId: taskId),
            _ => null,
          },
          child: Text(running ? context.localized.stop : context.localized.start),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final trigger in triggers)
            _TaskTriggerItem(
              trigger: trigger,
              onDelete: () => notifier.updateTaskTriggers(
                taskId: taskId,
                triggers: triggers.where((element) => element != trigger).toList(),
              ),
            ),
          SettingRow(
            label: context.localized.newTrigger,
            trailing: const Icon(Icons.add_rounded),
            onTap: () => showKinosWindow<void>(
              context,
              builder: (context) => _NewTaskTrigger(onCreate: (trigger) {
                notifier.updateTaskTriggers(
                  taskId: taskId,
                  triggers: [...triggers, trigger],
                );
                Navigator.of(context).pop();
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _NewTaskTrigger extends StatefulWidget {
  final Function(TaskTriggerInfo trigger) onCreate;
  const _NewTaskTrigger({
    required this.onCreate,
  });

  @override
  State<_NewTaskTrigger> createState() => _NewTaskTriggerState();
}

class _NewTaskTriggerState extends State<_NewTaskTrigger> {
  TaskTriggerInfoType _selectedType = TaskTriggerInfoType.intervaltrigger;

  TimeOfDay _selectedTime = const TimeOfDay(hour: 0, minute: 0);
  DayOfWeek _selectedDay = DayOfWeek.monday;

  List<TimeOfDay> get _timeOptions {
    return List.generate(48, (index) => TimeOfDay(hour: index ~/ 2, minute: (index % 2) * 30));
  }

  int? timeLimitInHours;

  Duration _selectedInterval = const Duration(minutes: 15);
  List<Duration> get _intervalOptions => [
        const Duration(minutes: 5),
        const Duration(minutes: 15),
        const Duration(minutes: 30),
        const Duration(hours: 1),
        const Duration(hours: 6),
        const Duration(hours: 12),
        const Duration(days: 1),
      ];

  @override
  Widget build(BuildContext context) {
return KinosWindow(
      title: context.localized.newTaskTrigger,
      width: AppPanel.width,
      scrolls: true,
      actions: [OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.localized.cancel)), FilledButton(
            onPressed: () {
              final trigger = TaskTriggerInfo(
                type: _selectedType,
                dayOfWeek: _selectedType == TaskTriggerInfoType.weeklytrigger ? _selectedDay : null,
                timeOfDayTicks: _selectedType != TaskTriggerInfoType.intervaltrigger
                    ? (_selectedTime.hour * 60 + _selectedTime.minute) * 600000000
                    : null,
                maxRuntimeTicks: timeLimitInHours != null ? Duration(hours: timeLimitInHours!).toRuntimeTicks : null,
                intervalTicks:
                    _selectedType == TaskTriggerInfoType.intervaltrigger ? _selectedInterval.toRuntimeTicks : null,
              );
              widget.onCreate(trigger);
            },
            child: Text(context.localized.create),
          )],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          EnumSelection(
            label: Text(context.localized.taskTriggerTypeName),
            current: _selectedType.label(context),
            itemBuilder: (context) {
              return TaskTriggerInfoType.values
                  .whereNot((element) => element == TaskTriggerInfoType.swaggerGeneratedUnknown)
                  .map(
                    (e) => ItemActionButton(
                      label: Text(e.label(context)),
                      action: () => setState(() => _selectedType = e),
                    ),
                  )
                  .toList();
            },
          ),
          if (_selectedType == TaskTriggerInfoType.weeklytrigger)
            EnumSelection(
              label: Text(context.localized.dayOfTheWeek),
              current: _selectedDay.label(context).capitalize(),
              itemBuilder: (context) {
                return DayOfWeek.values
                    .whereNot((element) => element == DayOfWeek.swaggerGeneratedUnknown)
                    .map(
                      (e) => ItemActionButton(
                        label: Text(e.label(context).capitalize()),
                        action: () => setState(() => _selectedDay = e),
                      ),
                    )
                    .toList();
              },
            ),
          if (_selectedType != TaskTriggerInfoType.intervaltrigger)
            EnumSelection(
              label: Text(context.localized.time),
              current: _selectedTime.format(context),
              itemBuilder: (context) {
                return _timeOptions
                    .map(
                      (e) => ItemActionButton(
                        label: Text(e.format(context)),
                        action: () {
                          setState(() {
                            _selectedTime = e;
                          });
                        },
                      ),
                    )
                    .toList();
              },
            )
          else
            EnumSelection(
              label: Text(context.localized.interval),
              current: _selectedInterval.toLogicalDuration(context),
              itemBuilder: (context) {
                return _intervalOptions
                    .map(
                      (e) => ItemActionButton(
                        label: Text(e.toLogicalDuration(context)),
                        action: () {
                          setState(() {
                            _selectedInterval = e;
                          });
                        },
                      ),
                    )
                    .toList();
              },
            ),
          OutlinedTextField(
            label: context.localized.taskTimeLimitInHours,
            keyboardType: TextInputType.number,
            onChanged: (value) {
              setState(() {
                timeLimitInHours = int.tryParse(value);
              });
            },
          ),
],
      ),
    );
  }
}

class _TaskTriggerItem extends StatelessWidget {
  final TaskTriggerInfo trigger;
  final Function() onDelete;
  const _TaskTriggerItem({
    required this.trigger,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final intervalTime = trigger.intervalTicks?.fromRuntimeTicks ?? Duration.zero;

    TimeOfDay tickToTimeOfDay(int ticks) {
      final duration = ticks.fromRuntimeTicks;
      return TimeOfDay(hour: duration.inHours % 24, minute: duration.inMinutes % 60);
    }

    final label = switch (trigger.type) {
      TaskTriggerInfoType.intervaltrigger =>
        context.localized.taskTriggerIntervalDesc(intervalTime.toLogicalDuration(context)),
      TaskTriggerInfoType.dailytrigger =>
        context.localized.taskTriggerDailyDesc(tickToTimeOfDay(trigger.timeOfDayTicks ?? 0).format(context)),
      TaskTriggerInfoType.weeklytrigger => context.localized.taskTriggerWeeklyDesc(
          trigger.dayOfWeek?.label(context) ?? "", tickToTimeOfDay(trigger.timeOfDayTicks ?? 0).format(context)),
      TaskTriggerInfoType.startuptrigger => context.localized.taskTriggerTypeStartup,
      _ => context.localized.unknown
    };
    final limit = trigger.maxRuntimeTicks ?? 0;
    return SettingRow(
      label: label,
      hint: limit > 0
          ? context.localized.taskTriggerTimeLimitSub(limit.fromRuntimeTicks.toLogicalDuration(context))
          : null,
      trailing: const Icon(Icons.close_rounded),
      onTap: () async {
        final yes = await confirmInPanel(context,
            title: context.localized.delete, body: label, accept: context.localized.delete, danger: true);
        if (yes) onDelete();
      },
    );
  }
}
