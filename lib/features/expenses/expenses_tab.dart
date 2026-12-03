import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/design/tokens.dart';
import '../../shared/format.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/staggered_entrance.dart';
import '../../shared/widgets/festival_dialog.dart';
import '../../shared/widgets/workspace_insets.dart';
import 'contribution_repository.dart';
import 'expense_category_icon.dart';
import 'expense_donut_chart.dart';
import 'expense_math.dart';
import 'expense_repository.dart';
import 'expense_balance_page.dart';

class ExpensesTab extends StatefulWidget {
  const ExpensesTab({
    required this.edition,
    required this.role,
    this.initialRows,
    this.initialMembers,
    this.initialSplits,
    this.onExpensesChanged,
    super.key,
  });
  final Map<String, dynamic> edition;
  final String role;
  final List<Map<String, dynamic>>? initialRows;
  final List<Map<String, dynamic>>? initialMembers;

  /// Reparto de cada gasto (id del gasto → filas user_id/amount_cents),
  /// para la tarjeta de saldo. Solo para pruebas.
  final Map<String, List<Map<String, dynamic>>>? initialSplits;
  final VoidCallback? onExpensesChanged;
  @override
  State<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<ExpensesTab> {
  late final db = Supabase.instance.client;
  late final repo = ExpenseRepository(db);
  late final String id = widget.edition['id'];
  List<Map<String, dynamic>> rows = [], members = [];
  bool loading = true;
  bool actionBusy = false;
  String? error;
  String category = 'all';
  String payerFilter = 'all';

  /// Reparto de cada gasto, para saber qué le toca pagar a quien mira.
  Map<String, List<Map<String, dynamic>>> splitsByExpense = {};

  /// Gasto cuyo pago con Stripe se está abriendo (uno cada vez).
  String? checkoutExpenseId;
  String? checkoutError;
  bool get canEdit =>
      widget.role != 'reader' && widget.edition['archived_at'] == null;
  static const categories = {
    'all': 'Todas',
    'equipment_rental': 'Alquiler de equipo',
    'posters': 'Cartelería',
    'decoration': 'Decoración',
    'workshop_supplies': 'Material de taller',
    'vendor': 'Proveedor',
    'transport': 'Transporte',
    'food': 'Comida',
    'other': 'Otros',
  };

  int? _parseCents(String value) {
    final normalized = value.trim().replaceAll(',', '.');
    final match = RegExp(r'^\d+(?:\.\d{1,2})?$').firstMatch(normalized);
    if (match == null) return null;
    final parts = normalized.split('.');
    final euros = int.tryParse(parts.first);
    if (euros == null) return null;
    final cents = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
    return euros * 100 + cents;
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialRows != null) {
      rows = widget.initialRows!;
      members = widget.initialMembers ?? [];
      splitsByExpense = widget.initialSplits ?? {};
      loading = false;
      return;
    }
    load();
  }

  /// Lee el reparto de cada gasto (mismas lecturas que la pantalla de
  /// balance). Si falla, la lista se sigue viendo, solo sin tarjeta de
  /// saldo.
  Future<void> _loadSplits(List<Map<String, dynamic>> expenses) async {
    try {
      final entries = await Future.wait(
        expenses.map((expense) async {
          final expenseId = expense['id'] as String;
          return MapEntry(expenseId, await repo.splits(expenseId));
        }),
      );
      if (mounted) setState(() => splitsByExpense = Map.fromEntries(entries));
    } catch (_) {
      if (mounted) setState(() => splitsByExpense = {});
    }
  }

  /// Abre el pago con Stripe de un gasto: el mismo flujo que el botón de
  /// la pantalla de balance.
  Future<void> _openCheckout(Map<String, dynamic> expense) async {
    if (checkoutExpenseId != null) return;
    final expenseId = expense['id'];
    if (expenseId is! String || expenseId.isEmpty) return;
    setState(() {
      checkoutExpenseId = expenseId;
      checkoutError = null;
    });
    try {
      final checkoutUrl = await ContributionRepository(db)
          .createCheckout(editionId: id, expenseId: expenseId);
      final launched = await launchUrl(
        Uri.parse(checkoutUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) throw StateError('No se pudo abrir Stripe Checkout.');
    } catch (e) {
      if (mounted) setState(() => checkoutError = '$e');
    } finally {
      if (mounted) setState(() => checkoutExpenseId = null);
    }
  }

  /// Gastos que pagó otra persona y en los que a quien mira le toca una
  /// parte: lo que tiene pendiente de pagar.
  List<({Map<String, dynamic> expense, String payer, int receive, int share})>
  _myPendingShares() {
    final me = db.auth.currentUser?.id;
    if (me == null) return const [];
    final pending =
        <
          ({Map<String, dynamic> expense, String payer, int receive, int share})
        >[];
    for (final expense in rows) {
      final payerId = expense['paid_by'];
      if (payerId == me) continue;
      final splits = splitsByExpense[expense['id']] ?? const [];
      final mine = splits.where((s) => s['user_id'] == me);
      final share = mine.isEmpty
          ? 0
          : (mine.first['amount_cents'] as int? ?? 0);
      if (share <= 0) continue;
      final payerSplit = splits.where((s) => s['user_id'] == payerId);
      final payerShare = payerSplit.isEmpty
          ? 0
          : (payerSplit.first['amount_cents'] as int? ?? 0);
      final payer = members.where((m) => m['user_id'] == payerId);
      pending.add((
        expense: expense,
        payer: payer.isEmpty
            ? 'Quien pagó'
            : (payer.first['display_name'] as String? ?? 'Quien pagó'),
        receive: (expense['amount_cents'] as int? ?? 0) - payerShare,
        share: share,
      ));
    }
    return pending;
  }

  Future<void> load({bool force = false}) async {
    if (widget.initialRows != null && !force) return;
    try {
      final expenses = await repo.list(id);
      final team = await db
          .from('edition_members')
          .select('user_id, role')
          .eq('edition_id', id);
      final memberIds = team
          .map((member) => member['user_id'] as String)
          .toList();
      final profiles = memberIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await db
                  .from('profiles')
                  .select('id,display_name')
                  .inFilter('id', memberIds),
            );
      final names = {
        for (final profile in profiles) profile['id']: profile['display_name'],
      };
      if (mounted) {
        setState(() {
          rows = expenses;
          members = List<Map<String, dynamic>>.from(team)
              .map(
                (member) => {
                  ...member,
                  'display_name': names[member['user_id']],
                },
              )
              .toList();
          loading = false;
          error = null;
        });
        await _loadSplits(expenses);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = '$e';
        });
      }
    }
  }

  Future<void> _reloadAfterExpenseChange() async {
    await load(force: true);
    if (mounted) widget.onExpensesChanged?.call();
  }

  Future<void> create([Map<String, dynamic>? existing]) async {
    if (actionBusy) return;
    if (members.isEmpty) return;
    final form = GlobalKey<FormState>();
    final title = TextEditingController(text: existing?['title'] ?? '');
    final amount = TextEditingController(
      text: existing == null
          ? ''
          : ((existing['amount_cents'] as int) / 100).toStringAsFixed(2),
    );
    final customAmounts = <String, TextEditingController>{
      for (final m in members) m['user_id']: TextEditingController(),
    };
    var payer = existing?['paid_by'] ?? db.auth.currentUser!.id;
    var selectedCategory = existing?['category'] ?? 'equipment_rental';
    var custom = existing != null;
    final selected = <String>{};
    final selectionOrder = <String>[];
    if (existing == null) {
      for (final member in members) {
        final uid = member['user_id'] as String;
        selected.add(uid);
        selectionOrder.add(uid);
      }
    } else {
      final oldSplits = await db
          .from('expense_splits')
          .select('user_id,amount_cents')
          .eq('expense_id', existing['id'])
          .order('selection_order');
      for (final split in oldSplits) {
        final uid = split['user_id'] as String;
        selected.add(uid);
        selectionOrder.add(uid);
        customAmounts[uid]?.text = ((split['amount_cents'] as int) / 100)
            .toStringAsFixed(2);
      }
    }
    final editionStart = DateUtils.dateOnly(
      DateTime.parse(widget.edition['start_date']),
    );
    final editionEnd = DateUtils.dateOnly(
      DateTime.parse(widget.edition['end_date']),
    );
    var day = DateUtils.dateOnly(
      DateTime.tryParse(existing?['expense_date'] ?? '') ?? editionStart,
    );
    var dateError =
        ExpenseMath.isDateWithinEdition(
          date: day,
          startDate: editionStart,
          endDate: editionEnd,
        )
        ? null
        : 'La fecha guardada está fuera del periodo de esta edición. Elige otra fecha.';
    String dateRangeMessage() =>
        'Selecciona una fecha entre ${dateFormat.format(editionStart)} y ${dateFormat.format(editionEnd)}.';
    // Si la pantalla se cerró mientras se cargaba el reparto, no hay
    // formulario que mostrar.
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => FestivalDialog(
          icon: Icons.receipt_long_rounded,
          title: Text(existing == null ? 'Nuevo gasto' : 'Editar gasto'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: title,
                      decoration: const InputDecoration(labelText: 'Concepto'),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Indica el concepto.'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Importe total',
                        prefixText: '€ ',
                      ),
                      validator: (v) {
                        final cents = _parseCents(v ?? '');
                        return cents == null || cents <= 0
                            ? 'Introduce un importe positivo.'
                            : null;
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: payer,
                      decoration: const InputDecoration(
                        labelText: 'Pagado por',
                      ),
                      items: members
                          .map(
                            (m) => DropdownMenuItem(
                              value: m['user_id'] as String,
                              child: Text(m['display_name'] ?? 'Miembro'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => update(() => payer = v!),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(labelText: 'Categoría'),
                      items: categories.entries
                          .where((e) => e.key != 'all')
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => update(() => selectedCategory = v!),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: dialogContext,
                          initialDate:
                              ExpenseMath.isDateWithinEdition(
                                date: day,
                                startDate: editionStart,
                                endDate: editionEnd,
                              )
                              ? day
                              : editionStart,
                          firstDate: editionStart,
                          lastDate: editionEnd,
                        );
                        if (d != null) {
                          update(() {
                            day = DateUtils.dateOnly(d);
                            dateError = null;
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_month),
                      label: Text(dateFormat.format(day)),
                    ),
                    if (dateError != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            dateError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    SwitchListTile(
                      title: const Text('Importes personalizados'),
                      value: custom,
                      onChanged: (v) => update(() => custom = v),
                    ),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Participantes del reparto',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    ...members.map((m) {
                      final uid = m['user_id'] as String;
                      return Row(
                        children: [
                          Expanded(
                            child: CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              value: selected.contains(uid),
                              title: Text(m['display_name'] ?? 'Miembro'),
                              onChanged: (v) => update(() {
                                if (v == true) {
                                  selected.add(uid);
                                  selectionOrder.add(uid);
                                } else {
                                  selected.remove(uid);
                                  selectionOrder.remove(uid);
                                }
                              }),
                            ),
                          ),
                          if (custom && selected.contains(uid))
                            SizedBox(
                              width: 105,
                              child: TextField(
                                controller: customAmounts[uid],
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  prefixText: '€ ',
                                  isDense: true,
                                ),
                              ),
                            ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (!ExpenseMath.isDateWithinEdition(
                  date: day,
                  startDate: editionStart,
                  endDate: editionEnd,
                )) {
                  update(() => dateError = dateRangeMessage());
                  return;
                }
                if (form.currentState!.validate() && selected.isNotEmpty) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Guardar gasto'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true) return;
    try {
      if (!ExpenseMath.isDateWithinEdition(
        date: day,
        startDate: editionStart,
        endDate: editionEnd,
      )) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(dateRangeMessage())));
        }
        return;
      }
      final cents = _parseCents(amount.text);
      if (cents == null || cents <= 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('El importe debe tener como máximo dos decimales.'),
            ),
          );
        }
        return;
      }
      final ids = selectionOrder.where(selected.contains).toList();
      final splits = custom
          ? [
              for (final uid in ids)
                {
                  'user_id': uid,
                  'amount_cents': _parseCents(customAmounts[uid]!.text) ?? 0,
                },
            ]
          : [
              for (var i = 0; i < ids.length; i++)
                {
                  'user_id': ids[i],
                  'amount_cents': ExpenseMath.equalSplit(cents, ids.length)[i],
                },
            ];
      final splitTotal = splits.fold<int>(
        0,
        (sum, split) => sum + (split['amount_cents'] as int),
      );
      if (custom &&
          (splits.any((split) => (split['amount_cents'] as int) <= 0) ||
              splitTotal != cents)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El reparto personalizado debe sumar exactamente el importe total y usar importes positivos.',
              ),
            ),
          );
        }
        return;
      }
      setState(() => actionBusy = true);
      try {
        await repo.save(
          editionId: id,
          title: title.text.trim(),
          cents: cents,
          date: day,
          category: selectedCategory,
          paidBy: payer,
          splits: splits,
          expenseId: existing?['id'],
        );
        await _reloadAfterExpenseChange();
      } catch (e) {
        if (mounted) {
          final message =
              e is PostgrestException &&
                  e.message.toLowerCase().contains('fecha del gasto')
              ? dateRangeMessage()
              : '$e';
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
      } finally {
        if (mounted) setState(() => actionBusy = false);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = rows
        .where(
          (r) =>
              (category == 'all' || r['category'] == category) &&
              (payerFilter == 'all' || r['paid_by'] == payerFilter),
        )
        .toList();
    // El gráfico respeta el filtro de persona pero no el de categoría,
    // para que siempre se vea el reparto completo.
    final payerRows = rows
        .where((r) => payerFilter == 'all' || r['paid_by'] == payerFilter)
        .toList();
    final slices = donutSlices(
      rows: payerRows,
      rankingRows: rows,
      labels: categories,
    );
    final pending = loading || error != null
        ? const <
            ({
              Map<String, dynamic> expense,
              String payer,
              int receive,
              int share,
            })
          >[]
        : _myPendingShares();
    final pad = MediaQuery.sizeOf(context).width > 900 ? 28.0 : 16.0;
    // El fondo (noche de feria) lo pone el espacio de la edición.
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          pad,
          pad + WorkspaceInsets.topOf(context),
          pad,
          pad + WorkspaceInsets.bottomOf(context),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Gastos',
                        style: TextStyle(
                          fontSize: 26,
                          letterSpacing: -0.3,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (canEdit)
                      FilledButton.icon(
                        onPressed: actionBusy ? null : create,
                        icon: const Icon(Icons.add),
                        label: const Text('Añadir gasto'),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (!loading && error == null && payerRows.isNotEmpty) ...[
                  ExpenseDonutCard(
                    slices: slices,
                    selected: category,
                    onSelect: (value) => setState(() => category = value),
                  ),
                  const SizedBox(height: 14),
                ],
                if (!loading && error == null && rows.isNotEmpty) ...[
                  _filters(),
                  const SizedBox(height: 12),
                ],
                if (loading)
                  const SkeletonList()
                else if (error != null)
                  EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'No se pudieron cargar los gastos.',
                    message: '$error',
                    problem: true,
                  )
                else if (shown.isEmpty)
                  EmptyState(
                    icon: Icons.receipt_long_rounded,
                    title: 'Todavía no hay gastos registrados.',
                    message: rows.isNotEmpty
                        ? 'Ningún gasto coincide con estos filtros.'
                        : canEdit
                        ? 'Pulsa «Añadir gasto» para registrar el primero.'
                        : null,
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final e = shown[index];
                      final payer = members.where(
                        (m) => m['user_id'] == e['paid_by'],
                      );
                      return StaggeredEntrance(
                        index: index,
                        child: Card(
                          color: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 8,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ExpenseBalancePage(
                                  expense: e,
                                  members: members,
                                ),
                              ),
                            ),
                            leading: Hero(
                              tag: expenseHeroTag(e['id']),
                              child: CircleAvatar(
                                backgroundColor:
                                    ExpenseCategoryIcon.backgroundFor(
                                      e['category'],
                                    ),
                                child: ExpenseCategoryIcon(e['category']),
                              ),
                            ),
                            title: Text(
                              e['title'],
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${dateLabel(e['expense_date'])} · Pagó ${payer.isEmpty ? 'equipo' : payer.first['display_name']}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  euro(e['amount_cents']),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                if (canEdit &&
                                    (widget.role == 'owner' ||
                                        e['created_by'] ==
                                            db.auth.currentUser!.id))
                                  PopupMenuButton<String>(
                                    onSelected: (action) async {
                                      if (action == 'edit') {
                                        await create(e);
                                        return;
                                      }
                                      final confirmed = await showDialog<bool>(
                                        context: context,
                                        builder: (dialogContext) => FestivalDialog(
                                          icon: Icons.delete_outline_rounded,
                                          danger: true,
                                          title: const Text('Eliminar gasto'),
                                          content: Text(
                                            '¿Eliminar «${e['title']}» y su reparto?',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(
                                                dialogContext,
                                                false,
                                              ),
                                              child: const Text('Cancelar'),
                                            ),
                                            FilledButton(
                                              onPressed: () => Navigator.pop(
                                                dialogContext,
                                                true,
                                              ),
                                              child: const Text('Eliminar'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirmed == true) {
                                        if (actionBusy) return;
                                        setState(() => actionBusy = true);
                                        try {
                                          await repo.delete(id, e['id']);
                                          await _reloadAfterExpenseChange();
                                        } catch (error) {
                                          if (mounted) {
                                            // Contexto de la pantalla (no el
                                            // de la fila, que puede haber
                                            // desaparecido).
                                            ScaffoldMessenger.of(
                                              this.context,
                                            ).showSnackBar(
                                              SnackBar(content: Text('$error')),
                                            );
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(() => actionBusy = false);
                                          }
                                        }
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Editar'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Eliminar'),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                // Lo que le toca pagar a quien mira, con su botón de Stripe.
                for (final item in pending) ...[
                  const SizedBox(height: 14),
                  _balanceCard(item),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Chip "Todas", un desplegable con todas las categorías y, si hay más
  /// de una persona, otro desplegable para filtrar por quién pagó.
  Widget _filters() {
    final payer = members.where((m) => m['user_id'] == payerFilter);
    final payerLabel = payerFilter == 'all' || payer.isEmpty
        ? 'Todas las personas'
        : (payer.first['display_name'] as String? ?? 'Miembro');
    final categoryLabel = category == 'all'
        ? 'Categoría'
        : (categories[category] ?? 'Categoría');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _chip(
              label: 'Todas',
              selected: category == 'all',
              onTap: () => setState(() => category = 'all'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: PopupMenuButton<String>(
              tooltip: 'Filtrar por categoría',
              onSelected: (value) => setState(() => category = value),
              itemBuilder: (_) => [
                for (final entry in categories.entries)
                  if (entry.key != 'all')
                    CheckedPopupMenuItem(
                      value: entry.key,
                      checked: category == entry.key,
                      child: Text(entry.value),
                    ),
              ],
              child: _chip(
                label: categoryLabel,
                selected: category != 'all',
                icon: Icons.category_outlined,
              ),
            ),
          ),
          if (members.length > 1)
            PopupMenuButton<String>(
              tooltip: 'Filtrar por persona pagadora',
              onSelected: (value) => setState(() => payerFilter = value),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'all',
                  child: Text('Todas las personas'),
                ),
                for (final m in members)
                  PopupMenuItem(
                    value: m['user_id'] as String,
                    child: Text(m['display_name'] as String? ?? 'Miembro'),
                  ),
              ],
              child: _chip(
                label: 'Pagó: $payerLabel',
                selected: payerFilter != 'all',
                icon: Icons.person_outline_rounded,
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    VoidCallback? onTap,
    IconData? icon,
  }) {
    final foreground = selected ? Colors.white : AppColors.ink;
    final content = AnimatedContainer(
      duration: AppMotion.fast,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: selected ? AppColors.green : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected ? AppColors.greenLight : Colors.white,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: foreground),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (icon != null) ...[
            const SizedBox(width: 2),
            Icon(Icons.arrow_drop_down_rounded, size: 20, color: foreground),
          ],
        ],
      ),
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(onTap: onTap, child: content),
    );
  }

  /// Tarjeta de saldo: quién debe recibir, cuánto te toca y el botón para
  /// pagarlo con Stripe (mismo flujo que la pantalla de balance).
  Widget _balanceCard(
    ({Map<String, dynamic> expense, String payer, int receive, int share}) item,
  ) {
    final busy = checkoutExpenseId == item.expense['id'];
    final title = (item.expense['title'] as String? ?? 'gasto').toLowerCase();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.mustard.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: AppColors.mustard,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.payments_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${item.payer} debe recibir ${euro(item.receive)}',
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tu parte de $title: ${euro(item.share)}',
                      style: const TextStyle(
                        color: AppColors.inkSoft,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: checkoutExpenseId != null
                  ? null
                  : () => _openCheckout(item.expense),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.greenDeep,
                foregroundColor: Colors.white,
              ),
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.credit_card_rounded),
              label: Text(
                busy
                    ? 'Abriendo Stripe...'
                    : 'Pagar ${euro(item.share)} con Stripe',
              ),
            ),
          ),
          if (checkoutError != null && busy == false)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                checkoutError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}
