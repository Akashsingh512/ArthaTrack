import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_haptics.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/models/transaction_model.dart';
import '../../../../services/ingestion/sms_sync_service.dart';
import '../../controllers/dashboard_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/transaction_controller.dart';
import '../../widgets/sms_sync_sheet.dart';
import '../transactions/widgets/add_cash_transaction_sheet.dart';
import '../transactions/widgets/edit_transaction_sheet.dart';
import '../cards/credit_cards_screen.dart';
import 'widgets/allocate_savings_sheet.dart';
import 'widgets/category_breakdown_chart.dart';
import 'widgets/monthly_budgets_card.dart';
import 'widgets/monthly_cash_flow_card.dart';
import 'widgets/net_worth_card.dart';
import 'widgets/recent_transactions_list.dart';

class DashboardScreen extends StatelessWidget {
  final VoidCallback onNavigateToTransactions;
  final VoidCallback onNavigateToSettings;

  const DashboardScreen({
    super.key,
    required this.onNavigateToTransactions,
    required this.onNavigateToSettings,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Consumer<DashboardController>(
      builder: (context, controller, child) {
        if (controller.isLoading && controller.netWorth == null) {
          return Center(
            child: CircularProgressIndicator(color: colors.emerald),
          );
        }

        final snapshot = controller.netWorth;

        // Today's captured transactions count (Direction 2c)
        final now = DateTime.now();
        final todayCount = controller.recentTransactions.where((t) {
          final d = DateTime.tryParse(t.date);
          return d != null && d.day == now.day && d.month == now.month && d.year == now.year;
        }).length;

        return RefreshIndicator(
          color: colors.emerald,
          backgroundColor: colors.surfaceElevated,
          onRefresh: () async {
            AppHaptics.light();
            try {
              final settings = Provider.of<SettingsController>(context, listen: false);
              if (settings.isSmsPermissionGranted) {
                await settings.syncSmsInbox();
              }
            } catch (_) {}
            await controller.loadDashboardData();
            if (context.mounted) {
              await Provider.of<TransactionController>(context, listen: false).loadTransactions();
            }
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top App Bar Greeting (Quiet Ledger)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          now.hour < 12
                              ? 'GOOD MORNING'
                              : (now.hour < 17 ? 'GOOD AFTERNOON' : 'GOOD EVENING'),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.6,
                            color: colors.amber,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ArthaTrack',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Consumer<SettingsController>(
                          builder: (context, settings, _) {
                            return Text(
                              settings.activeEngineLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: settings.isAiActive
                                    ? colors.aiEngine
                                    : colors.regexEngine,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(Icons.settings_outlined, color: colors.textPrimary, size: 22),
                      onPressed: () {
                        AppHaptics.light();
                        onNavigateToSettings();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Direction 2c: Ambient Capture Feed Bar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.bolt, color: colors.emerald, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          todayCount > 0
                              ? '$todayCount transaction${todayCount > 1 ? 's' : ''} captured today • SMS • UPI'
                              : 'Auto-capture active • SMS & notifications processed on-device',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: colors.emerald,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Net Worth Hero Card (Quiet Ledger 2a & 2d)
                if (snapshot != null)
                  NetWorthCard(
                    snapshot: snapshot,
                    onAddCash: () => _openAddCashSheet(context),
                    onSyncSms: () => _syncSms(context),
                    onSyncGmail: () => _syncGmail(context),
                  ),
                const SizedBox(height: 12),

                // Credit Cards: limits, due dates, points, lounge access
                InkWell(
                  onTap: () {
                    AppHaptics.light();
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CreditCardsScreen()),
                    );
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: colors.surfaceCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.credit_card, size: 20, color: colors.royalBlue),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Credit Cards',
                                  style: TextStyle(
                                      color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
                              Text('Limit, due dates, points & lounge access',
                                  style: TextStyle(color: colors.textMuted, fontSize: 11.5)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: colors.textMuted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Edge Case Alert: Payment Declined / Action Required
                if (controller.recentTransactions.any((t) => t.isFailed)) ...[
                  _FailedPaymentAlertBanner(
                    failedTransactions: controller.recentTransactions.where((t) => t.isFailed).toList(),
                    onTapTransaction: (tx) => _openEditSheet(context, tx),
                  ),
                  const SizedBox(height: 16),
                ],

                // Monthly Cash Flow: Received Income vs Total Expenses (Direction 2a)
                MonthlyCashFlowCard(
                  totalMonthlyIncome: controller.totalMonthlyIncome,
                  totalMonthlyExpense: controller.totalMonthlyExpense,
                  onAllocateSavings: () => _openAllocateSavingsSheet(context, controller.netCashFlow),
                ),
                const SizedBox(height: 18),

                // Category Budgets Card
                MonthlyBudgetsCard(
                  budgets: controller.budgetProgressList,
                ),
                const SizedBox(height: 18),

                // Category Expense Breakdown Chart ("Where it went")
                CategoryBreakdownChart(
                  categoryExpenses: controller.categoryExpenses,
                  totalMonthlyExpense: controller.totalMonthlyExpense,
                ),
                const SizedBox(height: 18),

                // Recent Transactions List ("Latest")
                RecentTransactionsList(
                  transactions: controller.recentTransactions,
                  onViewAll: onNavigateToTransactions,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openAddCashSheet(BuildContext context) {
    AppHaptics.medium();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (context) => const AddCashTransactionSheet(),
    ).then((_) {
      Provider.of<DashboardController>(context, listen: false).loadDashboardData();
      Provider.of<TransactionController>(context, listen: false).loadTransactions();
    });
  }

  void _openAllocateSavingsSheet(BuildContext context, double netSavings) {
    AppHaptics.medium();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (context) => AllocateSavingsSheet(netSavings: netSavings),
    ).then((_) {
      Provider.of<DashboardController>(context, listen: false).loadDashboardData();
      Provider.of<TransactionController>(context, listen: false).loadTransactions();
    });
  }

  Future<void> _syncSms(BuildContext context) async {
    AppHaptics.medium();
    await SmsSyncSheet.show(context);
  }

  Future<void> _syncGmail(BuildContext context) async {
    AppHaptics.medium();
    final settings = Provider.of<SettingsController>(context, listen: false);
    final dashboard = Provider.of<DashboardController>(context, listen: false);
    final scaffold = ScaffoldMessenger.of(context);

    try {
      scaffold.showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
              SizedBox(width: 12),
              Text('Connecting to Google / Gmail...'),
            ],
          ),
          duration: Duration(seconds: 4),
        ),
      );

      if (!settings.gmailService.isSignedIn) {
        await settings.gmailService.signIn();
      }

      final count = await settings.gmailService.scanRecentEmails();
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Successfully imported $count new transactions from Gmail!'),
          backgroundColor: AppColors.emerald,
        ),
      );

      await dashboard.loadDashboardData();
    } catch (e) {
      scaffold.showSnackBar(
        SnackBar(
          content: Text(
            'Google Connection Notice: $e\nTip: Use offline "Sync SMS" which requires no Google Cloud configuration!',
          ),
          backgroundColor: AppColors.surfaceElevated,
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  void _openEditSheet(BuildContext context, TransactionModel tx) {
    AppHaptics.light();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => EditTransactionSheet(transaction: tx),
    ).then((_) {
      Provider.of<DashboardController>(context, listen: false).loadDashboardData();
      Provider.of<TransactionController>(context, listen: false).loadTransactions();
    });
  }
}

class _FailedPaymentAlertBanner extends StatelessWidget {
  final List<TransactionModel> failedTransactions;
  final Function(TransactionModel) onTapTransaction;

  const _FailedPaymentAlertBanner({
    required this.failedTransactions,
    required this.onTapTransaction,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final latest = failedTransactions.first;
    final count = failedTransactions.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.ruby.withOpacity(colors.isDark ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.ruby.withOpacity(0.35)),
      ),
      child: InkWell(
        onTap: () => onTapTransaction(latest),
        borderRadius: BorderRadius.circular(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.ruby.withOpacity(0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.warning_amber_rounded, color: colors.ruby, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        count > 1 ? '$count Payments Declined' : 'Payment Declined by Bank',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.ruby,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Details',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.royalBlue,
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 14, color: colors.royalBlue),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${latest.merchant}: ${IndianCurrencyFormatter.format(latest.amount)} was declined${latest.failureReason != null ? ' (${latest.failureReason})' : ''}. Balance was protected.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors.textSecondary,
                      height: 1.3,
                    ),
                  ),
                  if (latest.supportRecourse != null && latest.supportRecourse!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.shield_outlined, size: 12, color: colors.amber),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            latest.supportRecourse!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: colors.amber,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


