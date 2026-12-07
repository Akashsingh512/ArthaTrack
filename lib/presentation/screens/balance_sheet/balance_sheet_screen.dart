import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_haptics.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../controllers/balance_sheet_controller.dart';
import '../../controllers/dashboard_controller.dart';
import 'widgets/add_edit_asset_sheet.dart';
import 'widgets/add_edit_debt_sheet.dart';

class BalanceSheetScreen extends StatefulWidget {
  const BalanceSheetScreen({super.key});

  @override
  State<BalanceSheetScreen> createState() => _BalanceSheetScreenState();
}

class _BalanceSheetScreenState extends State<BalanceSheetScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        AppHaptics.selection();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<BalanceSheetController>(
        context,
        listen: false,
      ).loadBalanceSheet();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BalanceSheetController>(
      builder: (context, controller, child) {
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 64,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NET WORTH, ASSETS & DEBTS',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                    color: context.colors.amber,
                  ),
                ),
                const SizedBox(height: 2),
                const Text('Wealth'),
              ],
            ),
            bottom: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              dividerColor: Colors.transparent,
              indicatorSize: TabBarIndicatorSize.label,
              indicatorWeight: 3,
              indicatorColor: AppColors.emerald,
              labelColor: AppColors.emerald,
              unselectedLabelColor: AppColors.textMuted,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              tabs: const [
                Tab(text: 'Overview'),
                Tab(text: 'Accounts'),
                Tab(text: 'Assets'),
                Tab(text: 'Debts'),
              ],
            ),
          ),
          body: controller.isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.emerald),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildOverviewTab(context, controller),
                    _buildAccountsTab(context, controller),
                    _buildAssetsTab(context, controller),
                    _buildDebtsTab(context, controller),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildOverviewTab(
    BuildContext context,
    BalanceSheetController controller,
  ) {
    final colors = context.colors;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Net Worth Headline Card (Quiet Ledger)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.surfaceCard,
              gradient: colors.isDark
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF172544), Color(0xFF0E1527)],
                    )
                  : null,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: colors.isDark ? colors.amber.withOpacity(0.22) : colors.border,
              ),
              boxShadow: colors.isDark
                  ? [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.4),
                        blurRadius: 26,
                        offset: const Offset(0, 12),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: colors.emerald,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'NET FINANCIAL WORTH',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  IndianCurrencyFormatter.format(controller.netWorth),
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Total Assets + Bank Balances − Total Liabilities',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Liquid Bank Balances Card
          _SummaryCard(
            title: 'Liquid Bank & Cash',
            subtitle: '${controller.accounts.length} linked accounts',
            amount: controller.totalLiquid,
            color: colors.liquid,
            icon: Icons.account_balance,
            onTap: () => _tabController.animateTo(1),
          ),
          const SizedBox(height: 12),

          // Total Assets Card
          _SummaryCard(
            title: 'Total Assets (Gold, Equity, Property)',
            subtitle: '${controller.assets.length} active investments',
            amount: controller.totalAssets,
            color: colors.asset,
            icon: Icons.trending_up,
            onTap: () => _tabController.animateTo(2),
          ),
          const SizedBox(height: 12),

          // Total Debts Card
          _SummaryCard(
            title: 'Total Liabilities & Debts',
            subtitle: '${controller.debts.length} active loans',
            amount: controller.totalDebts,
            color: colors.debt,
            icon: Icons.credit_score,
            onTap: () => _tabController.animateTo(3),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountsTab(
    BuildContext context,
    BalanceSheetController controller,
  ) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.liquid,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add Account',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        onPressed: () {
          AppHaptics.medium();
          _showAddAccountDialog(context, controller);
        },
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
        itemCount: controller.accounts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final acc = controller.accounts[index];
          final isCredit = acc.isCreditCard;

          return Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (isCredit ? AppColors.ruby : AppColors.liquid)
                      .withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isCredit
                      ? Icons.credit_card
                      : (acc.isCash ? Icons.money : Icons.account_balance),
                  color: isCredit ? AppColors.ruby : AppColors.liquid,
                  size: 20,
                ),
              ),
              title: Text(
                acc.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                acc.type,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
              onTap: () {
                AppHaptics.light();
                _showEditAccountDialog(context, controller, acc);
              },
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    IndianCurrencyFormatter.format(acc.balance.abs()),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: acc.balance < 0
                          ? AppColors.ruby
                          : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.edit, size: 14, color: AppColors.emerald),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAssetsTab(
    BuildContext context,
    BalanceSheetController controller,
  ) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.asset,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add Asset',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        onPressed: () {
          AppHaptics.medium();
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppColors.surface,
            builder: (context) => const AddEditAssetSheet(),
          );
        },
      ),
      body: controller.assets.isEmpty
          ? const Center(
              child: Text(
                'No assets added yet.',
                style: TextStyle(color: AppColors.textMuted),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              itemCount: controller.assets.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final asset = controller.assets[index];

                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.asset.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.stars,
                        color: AppColors.asset,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      asset.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${asset.category}${asset.interestRate > 0 ? ' • ${asset.interestRate}% return' : ''}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          IndianCurrencyFormatter.format(asset.amount),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: AppColors.asset,
                          ),
                        ),
                        PopupMenuButton<String>(
                          icon: const Icon(
                            Icons.more_vert,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                          color: AppColors.surfaceElevated,
                          onSelected: (val) {
                            if (val == 'edit') {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: AppColors.surface,
                                builder: (context) =>
                                    AddEditAssetSheet(existingAsset: asset),
                              );
                            } else if (val == 'delete') {
                              controller.deleteAsset(asset.id!);
                              Provider.of<DashboardController>(
                                context,
                                listen: false,
                              ).loadDashboardData();
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildDebtsTab(
    BuildContext context,
    BalanceSheetController controller,
  ) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.debt,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add Liability',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        onPressed: () {
          AppHaptics.medium();
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppColors.surface,
            builder: (context) => const AddEditDebtSheet(),
          );
        },
      ),
      body: controller.debts.isEmpty
          ? const Center(
              child: Text(
                'No liabilities or debts recorded.',
                style: TextStyle(color: AppColors.textMuted),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              itemCount: controller.debts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final debt = controller.debts[index];

                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.debt.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.credit_score,
                        color: AppColors.debt,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      debt.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${debt.category}${debt.interestRate > 0 ? ' • ${debt.interestRate}% p.a.' : ''}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          IndianCurrencyFormatter.format(debt.amount),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: AppColors.debt,
                          ),
                        ),
                        PopupMenuButton<String>(
                          icon: const Icon(
                            Icons.more_vert,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                          color: AppColors.surfaceElevated,
                          onSelected: (val) {
                            if (val == 'edit') {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: AppColors.surface,
                                builder: (context) =>
                                    AddEditDebtSheet(existingDebt: debt),
                              );
                            } else if (val == 'delete') {
                              controller.deleteDebt(debt.id!);
                              Provider.of<DashboardController>(
                                context,
                                listen: false,
                              ).loadDashboardData();
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  void _showAddAccountDialog(
    BuildContext context,
    BalanceSheetController controller,
  ) {
    final nameCtrl = TextEditingController();
    final balCtrl = TextEditingController();
    String type = 'SAVINGS';

    showDialog(
      context: context,
      builder: (ctx) {
        final colors = context.colors;
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: colors.border),
              ),
              title: Text(
                'Add Bank Account',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(color: colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Account Name',
                      labelStyle: TextStyle(color: colors.textMuted),
                      hintText: 'e.g. HDFC Salary, ICICI Card',
                      hintStyle: TextStyle(
                        color: colors.textMuted.withOpacity(0.6),
                      ),
                      filled: true,
                      fillColor: colors.surfaceElevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: colors.emerald,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: type,
                    dropdownColor: colors.surface,
                    style: TextStyle(color: colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Account Type',
                      labelStyle: TextStyle(color: colors.textMuted),
                      filled: true,
                      fillColor: colors.surfaceElevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: colors.emerald,
                          width: 1.5,
                        ),
                      ),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'SAVINGS',
                        child: Text(
                          'Savings Bank',
                          style: TextStyle(color: colors.textPrimary),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'CREDIT_CARD',
                        child: Text(
                          'Credit Card',
                          style: TextStyle(color: colors.textPrimary),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'CASH',
                        child: Text(
                          'Cash Wallet',
                          style: TextStyle(color: colors.textPrimary),
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setStateDialog(() => type = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: balCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: TextStyle(color: colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Current Balance',
                      labelStyle: TextStyle(color: colors.textMuted),
                      prefixText: '₹ ',
                      prefixStyle: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      filled: true,
                      fillColor: colors.surfaceElevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: colors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: colors.emerald,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.emerald,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () async {
                    if (nameCtrl.text.trim().isNotEmpty) {
                      final balance =
                          double.tryParse(
                            balCtrl.text.replaceAll(',', '').trim(),
                          ) ??
                          0.0;
                      await controller.addAccount(
                        name: nameCtrl.text.trim(),
                        type: type,
                        balance: balance,
                      );
                      if (context.mounted) {
                        Provider.of<DashboardController>(
                          context,
                          listen: false,
                        ).loadDashboardData();
                        Navigator.pop(ctx);
                      }
                    }
                  },
                  child: const Text(
                    'Add Account',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showEditAccountDialog(
    BuildContext context,
    BalanceSheetController controller,
    dynamic acc,
  ) {
    final colors = context.colors;
    final balCtrl = TextEditingController(
      text: acc.balance == 0.0 ? '' : acc.balance.abs().toStringAsFixed(2),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.border),
        ),
        title: Text(
          'Set Balance for ${acc.name}',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              acc.isCreditCard
                  ? 'Enter outstanding credit card dues'
                  : 'Enter current available bank balance',
              style: TextStyle(fontSize: 13, color: colors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: balCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                labelText: 'Balance / Amount',
                labelStyle: TextStyle(color: colors.textMuted),
                prefixText: '₹ ',
                prefixStyle: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
                filled: true,
                fillColor: colors.surfaceElevated,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colors.emerald, width: 2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: colors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.emerald,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () async {
              AppHaptics.medium();
              final val =
                  double.tryParse(balCtrl.text.replaceAll(',', '').trim()) ??
                  0.0;
              final target = acc.isCreditCard && val > 0 ? -val : val;
              await controller.updateAccountBalance(acc.id!, target);
              if (context.mounted) {
                Provider.of<DashboardController>(
                  context,
                  listen: false,
                ).loadDashboardData();
                Navigator.pop(ctx);
              }
            },
            child: const Text(
              'Save Balance',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final double amount;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  const _SummaryCard({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    IndianCurrencyFormatter.format(amount),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 12,
                    color: context.colors.textMuted,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
