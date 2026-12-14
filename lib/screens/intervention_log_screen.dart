import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import '../theme/frozenguard_theme.dart';
import 'clamp_state_widgets.dart';

class InterventionLogScreen extends StatelessWidget {
  const InterventionLogScreen({
    super.key,
    required this.entries,
    required this.units,
    required this.lang,
    required this.onAdd,
    this.isOffline = false,
    this.viewState,
    this.isStale = false,
    this.errorDetail,
    this.onRetry,
  });

  final List<InterventionEntry> entries;
  final List<UnitClampConfig> units;
  final AppLang lang;
  final ValueChanged<InterventionEntry> onAdd;
  final bool isOffline;
  final ScreenViewState? viewState;
  final bool isStale;
  final String? errorDetail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = ClampStrings(lang);
    return Directionality(
      textDirection: lang.direction,
      child: Scaffold(
        appBar: AppBar(title: Text(strings.interventionsTitle)),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: units.isEmpty ? null : () => _showForm(context, strings),
          icon: const Icon(Icons.add),
          label: Text(strings.addInterventionBtn),
        ),
        body: Column(
          children: [
            OfflineAndStaleBanners(
              isOffline: isOffline,
              isStale: isStale,
              staleThresholdMinutes: 15,
              strings: strings,
            ),
            Expanded(
              child: ScreenBodyStateView(
                state:
                    viewState ??
                    (entries.isEmpty
                        ? ScreenViewState.empty
                        : ScreenViewState.ready),
                strings: strings,
                emptyOverride: strings.emptyInterventions,
                errorDetail: errorDetail,
                onRetry: onRetry,
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final details = <String>[
                      entry.unitName,
                      strings.formatTimestamp(entry.loggedAtMs),
                      if (entry.notes.isNotEmpty) entry.notes,
                      if (entry.resetBaseline) strings.resetBaselineSwitch,
                    ].join('\n');
                    return Card(
                      child: ListTile(
                        minVerticalPadding: 12,
                        leading: const Icon(
                          Icons.build_circle_outlined,
                          color: FrozenGuardTheme.brand,
                        ),
                        title: Text(entry.actionSummary),
                        subtitle: Text(details),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showForm(BuildContext context, ClampStrings strings) async {
    final action = TextEditingController();
    final notes = TextEditingController();
    var reset = false;
    UnitClampConfig selectedUnit = units.first;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(strings.addInterventionBtn),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<UnitClampConfig>(
                initialValue: selectedUnit,
                decoration: InputDecoration(labelText: strings.unitLabel),
                items: [
                  for (final unit in units)
                    DropdownMenuItem(
                      value: unit,
                      child: Text(strings.unitName(unit)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => selectedUnit = value);
                },
              ),
              TextField(
                controller: action,
                decoration: InputDecoration(
                  labelText: strings.actionSummaryField,
                ),
              ),
              TextField(
                controller: notes,
                decoration: InputDecoration(labelText: strings.notesField),
              ),
              CheckboxListTile(
                value: reset,
                onChanged: (value) =>
                    setDialogState(() => reset = value ?? false),
                title: Text(strings.resetBaselineSwitch),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(strings.cancelBtn),
            ),
            FilledButton(
              onPressed: () {
                if (action.text.trim().isEmpty) return;
                onAdd(
                  InterventionEntry(
                    interventionId: DateTime.now().microsecondsSinceEpoch
                        .toString(),
                    unitId: selectedUnit.unitId,
                    unitName: strings.unitName(selectedUnit),
                    actionSummary: action.text.trim(),
                    notes: notes.text.trim(),
                    resetBaseline: reset,
                    loggedAtMs: DateTime.now().millisecondsSinceEpoch,
                  ),
                );
                Navigator.pop(dialogContext);
              },
              child: Text(strings.saveBtn),
            ),
          ],
        ),
      ),
    );
    action.dispose();
    notes.dispose();
  }
}
