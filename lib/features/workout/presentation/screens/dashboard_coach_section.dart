part of 'dashboard_screen.dart';

class _ReminderNudgeCard extends StatelessWidget {
  const _ReminderNudgeCard({required this.suggestion});

  final ReminderOptimizationSuggestion suggestion;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return GtgGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.reminderOptimizationTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            ReminderUiPolicy.buildOptimizationMessage(
              l10n: l10n,
              suggestion: suggestion,
            ),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => context.push('/settings/reminders'),
            child: Text(l10n.reminderOptimizationApply),
          ),
        ],
      ),
    );
  }
}
