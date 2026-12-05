import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/format.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/staggered_entrance.dart';
import 'expense_category_icon.dart';
import 'expense_math.dart';
import 'expense_repository.dart';
import 'contribution_repository.dart';

class ExpenseBalancePage extends StatefulWidget {
  const ExpenseBalancePage({
    required this.expense,
    required this.members,
    this.initialSplits,
    super.key,
  });
  final Map<String, dynamic> expense;
  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>>? initialSplits;

  @override
  State<ExpenseBalancePage> createState() => _ExpenseBalancePageState();
}

class _ExpenseBalancePageState extends State<ExpenseBalancePage> {
  late final repo = ExpenseRepository(Supabase.instance.client);
  late final contributions = ContributionRepository(Supabase.instance.client);
  List<_ExpenseBalanceRow> rows = [];
  String? error;
  String? checkoutError;
  bool checkoutBusy = false;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    final initialSplits = widget.initialSplits;
    if (initialSplits != null) {
      rows = _balanceRows(initialSplits);
      loading = false;
      return;
    }
    load();
  }

  Future<void> load() async {
    try {
      final splits = await repo.splits(widget.expense['id'] as String);
      if (!mounted) return;
      setState(() {
        rows = _balanceRows(splits);
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = '$e';
        });
      }
    }
  }

  List<_ExpenseBalanceRow> _balanceRows(List<Map<String, dynamic>> splits) {
    final names = {
      for (final member in widget.members)
        member['user_id'] as String:
            member['display_name'] as String? ?? 'Miembro',
    };
    final payerId = widget.expense['paid_by'] as String;
    final amountCents = widget.expense['amount_cents'] as int;
    final balances = splits.map((split) {
      final userId = split['user_id'] as String;
      final owedCents = split['amount_cents'] as int;
      final paidCents = userId == payerId ? amountCents : 0;
      return _ExpenseBalanceRow(
        userId: userId,
        name: names[userId] ?? 'Miembro',
        owedCents: owedCents,
        balanceCents: ExpenseMath.balance(
          paidCents: paidCents,
          assignedCents: owedCents,
        ),
      );
    }).toList();

    if (!balances.any((row) => row.userId == payerId)) {
      balances.insert(
        0,
        _ExpenseBalanceRow(
          userId: payerId,
          name: names[payerId] ?? 'Miembro',
          owedCents: 0,
          balanceCents: amountCents,
        ),
      );
    }
    return balances;
  }

  Future<void> _openCheckout() async {
    if (checkoutBusy) return;
    final editionId = widget.expense['edition_id'];
    if (editionId is! String || editionId.isEmpty) {
      setState(() => checkoutError = 'El gasto no tiene una edición válida.');
      return;
    }
    setState(() {
      checkoutBusy = true;
      checkoutError = null;
    });
    try {
      final expenseId = widget.expense['id'];
      if (expenseId is! String || expenseId.isEmpty) {
        throw StateError('El gasto no tiene un identificador válido.');
      }
      final checkoutUrl = await contributions.createCheckout(
        editionId: editionId,
        expenseId: expenseId,
      );
      final launched = await launchUrl(
        Uri.parse(checkoutUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) throw StateError('No se pudo abrir Stripe Checkout.');
    } catch (e) {
      if (mounted) setState(() => checkoutError = '$e');
    } finally {
      if (mounted) setState(() => checkoutBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expense = widget.expense;
    final payer = widget.members.firstWhere(
      (member) => member['user_id'] == expense['paid_by'],
      orElse: () => <String, dynamic>{},
    );
    final payerName = payer['display_name'] as String? ?? 'Miembro';
    final receivables = rows.where((row) => row.balanceCents > 0).toList();
    final totalToReceive = receivables.fold<int>(
      0,
      (sum, row) => sum + row.balanceCents,
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF9F5E9),
      appBar: AppBar(
        title: const Text('Balance'),
        backgroundColor: const Color(0xFFF9F5E9),
        surfaceTintColor: Colors.transparent,
      ),
      body: loading
          ? const SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: SkeletonList(count: 5),
            )
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudo cargar el balance.\n$error',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: constraints.maxWidth >= 700 ? 24 : 16,
                  vertical: 20,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _expenseCard(expense),
                        const SizedBox(height: 20),
                        _sectionTitle('Pagado por'),
                        _payerCard(payerName, expense['amount_cents'] as int),
                        const SizedBox(height: 20),
                        _sectionTitle('Reparto del gasto'),
                        ...rows.indexed.map(
                          (entry) => StaggeredEntrance(
                            index: entry.$1,
                            child: _participantCard(entry.$2),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _sectionTitle('Resultado'),
                        _resultCard(receivables, totalToReceive),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _expenseCard(Map<String, dynamic> expense) => Card(
    color: const Color(0xFFE5F8E8),
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Hero(
            tag: expenseHeroTag(expense['id']),
            child: CircleAvatar(
              backgroundColor: Colors.white,
              child: ExpenseCategoryIcon(expense['category'] as String?),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense['title'] as String? ?? 'Gasto',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  dateLabel(expense['expense_date'] as String),
                  style: const TextStyle(
                    color: Color(0xFF57675B),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            euro(expense['amount_cents'] as int),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    ),
  );

  Widget _payerCard(String name, int paidCents) => Card(
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          _avatar(name, const Color(0xFFD8F6D8), const Color(0xFF16834A)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            euro(paidCents),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );

  Widget _participantCard(_ExpenseBalanceRow row) {
    final positive = row.balanceCents > 0;
    final negative = row.balanceCents < 0;
    final color = positive
        ? const Color(0xFF16834A)
        : negative
        ? const Color(0xFFC64F45)
        : const Color(0xFF526C9A);
    final avatarColor = positive
        ? const Color(0xFFD8F6D8)
        : negative
        ? const Color(0xFFFFE1DA)
        : const Color(0xFFE5EAFF);
    final status = positive
        ? 'Debe recibir'
        : negative
        ? 'Debe pagar'
        : 'Al día';
    final balanceText = positive
        ? '+${euro(row.balanceCents)}'
        : euro(row.balanceCents);
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final canPay = negative && row.userId == currentUserId;
    final phone = MediaQuery.sizeOf(context).width < 600;

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          children: [
            Row(
              children: [
                _avatar(row.name, avatarColor, color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Le corresponde: ${euro(row.owedCents)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF66706A),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      balanceText,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      status,
                      style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (canPay) ...[
              const SizedBox(height: 12),
              // Mismo tamaño que el resto de botones: píldora centrada del
              // ancho de su texto (42 de alto en el móvil, 48 si no).
              SizedBox(
                height: phone ? 42 : 48,
                child: FilledButton.icon(
                  onPressed: checkoutBusy ? null : _openCheckout,
                  style: FilledButton.styleFrom(
                    minimumSize: Size(0, phone ? 42 : 48),
                    padding: EdgeInsets.symmetric(horizontal: phone ? 26 : 28),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(phone ? 21 : 24),
                    ),
                    textStyle: TextStyle(
                      fontSize: phone ? 14 : 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: checkoutBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(Icons.credit_card_rounded, size: phone ? 20 : 22),
                  label: Text(
                    checkoutBusy
                        ? 'Abriendo Stripe...'
                        : 'Pagar ${euro(-row.balanceCents)} con Stripe',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (checkoutError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    checkoutError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _resultCard(List<_ExpenseBalanceRow> receivables, int totalToReceive) {
    final result = receivables.length == 1
        ? '${receivables.single.name} debe recibir ${euro(totalToReceive)}'
        : receivables.isEmpty
        ? 'No hay saldo pendiente'
        : 'Total que se debe recibir: ${euro(totalToReceive)}';
    return Card(
      color: const Color(0xFFFFF3CF),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(
              Icons.monetization_on_rounded,
              color: Color(0xFFD79A00),
              size: 32,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                result,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatar(String name, Color background, Color foreground) =>
      CircleAvatar(
        radius: 18,
        backgroundColor: background,
        foregroundColor: foreground,
        child: Text(
          name.trim().isEmpty ? 'M' : name.trim()[0].toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      );
}

class _ExpenseBalanceRow {
  const _ExpenseBalanceRow({
    required this.userId,
    required this.name,
    required this.owedCents,
    required this.balanceCents,
  });

  final String userId;
  final String name;
  final int owedCents;
  final int balanceCents;
}
