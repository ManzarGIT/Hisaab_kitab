import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../../database/database.dart';
import '../../main.dart';

class GroupDetailScreen extends ConsumerStatefulWidget {
  final ContriGroup group;
  const GroupDetailScreen({super.key, required this.group});
  @override
  ConsumerState<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends ConsumerState<GroupDetailScreen>
    with SingleTickerProviderStateMixin {
  final _uuid = const Uuid();
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── CORE FIX: fetch fresh data from DB, then recalculate ──
  Future<void> _recalculateAllSplits(AppDatabase db) async {
    // Always fetch LATEST members and expenses directly from DB
    final members = await db.getMembersOfGroup(widget.group.id);
    final expenses = await db.getExpensesForGroup(widget.group.id);

    if (members.isEmpty || expenses.isEmpty) return;

    for (final expense in expenses) {
      // Delete ALL old splits for this expense
      await db.deleteAllSplitsForExpense(expense.id);

      // New equal share
      final shareAmount = expense.amount / members.length;

      // Reinsert for every current member
      for (final member in members) {
        await db.insertSplit(ExpenseSplit(
          id: _uuid.v4(),
          expenseId: expense.id,
          memberId: member.id,
          shareAmount: shareAmount,
          isSettled: member.id == expense.paidByMemberId,
          settledAt:
              member.id == expense.paidByMemberId ? DateTime.now() : null,
        ));
      }
    }
  }

  void _showAddMemberDialog(
      AppDatabase db, List<GroupExpense> currentExpenses) {
    String name = '';
    String phone = '';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Member'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: (v) => name = v,
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Phone (optional)'),
              onChanged: (v) => phone = v,
            ),
            if (currentExpenses.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline,
                        color: Colors.orange, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${currentExpenses.length} existing expense(s) will be recalculated to include this member.',
                        style:
                            const TextStyle(fontSize: 12, color: Colors.orange),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6A1B9A)),
            onPressed: () async {
              if (name.isNotEmpty) {
                // 1 — Insert new member
                await db.insertMember(GroupMember(
                  id: _uuid.v4(),
                  groupId: widget.group.id,
                  name: name,
                  phone: phone.isNotEmpty ? phone : null,
                ));

                // 2 — Recalculate using fresh DB data
                await _recalculateAllSplits(db);

                if (context.mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(currentExpenses.isNotEmpty
                          ? '$name added. ${currentExpenses.length} expense(s) recalculated!'
                          : '$name added to group.'),
                      backgroundColor: const Color(0xFF6A1B9A),
                    ),
                  );
                }
              }
            },
            child: const Text('Add', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteMember(AppDatabase db, GroupMember member,
      List<GroupExpense> currentExpenses) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Member'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Remove "${member.name}" from this group?'),
            if (currentExpenses.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber,
                        color: Colors.red, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${currentExpenses.length} expense(s) will be recalculated among remaining members.',
                        style: const TextStyle(fontSize: 12, color: Colors.red),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      // 1 — Delete member first
      await db.deleteMember(member.id);

      // 2 — Recalculate using fresh DB data (member already gone)
      await _recalculateAllSplits(db);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${member.name} removed. Expenses recalculated!'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showAddExpenseDialog(AppDatabase db, List<GroupMember> members) {
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one member first!')),
      );
      return;
    }
    String title = '';
    double amount = 0;
    String notes = '';
    String selectedMemberId = members.first.id;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Expense'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  decoration: const InputDecoration(labelText: 'Title'),
                  onChanged: (v) => title = v,
                ),
                TextField(
                  decoration:
                      const InputDecoration(labelText: 'Total Amount (₹)'),
                  keyboardType: TextInputType.number,
                  onChanged: (v) =>
                      setDialogState(() => amount = double.tryParse(v) ?? 0),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selectedMemberId,
                  decoration: const InputDecoration(labelText: 'Paid by'),
                  items: members
                      .map((m) =>
                          DropdownMenuItem(value: m.id, child: Text(m.name)))
                      .toList(),
                  onChanged: (v) => setDialogState(
                      () => selectedMemberId = v ?? members.first.id),
                ),
                TextField(
                  decoration:
                      const InputDecoration(labelText: 'Notes (optional)'),
                  onChanged: (v) => notes = v,
                ),
                if (amount > 0)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.purple.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.purple.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Split among ${members.length} members',
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFF6A1B9A)),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '₹${(amount / members.length).toStringAsFixed(2)} per person',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Color(0xFF6A1B9A)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6A1B9A)),
              onPressed: () async {
                if (title.isNotEmpty && amount > 0) {
                  final expenseId = _uuid.v4();
                  final shareAmount = amount / members.length;
                  await db.insertExpense(GroupExpense(
                    id: expenseId,
                    groupId: widget.group.id,
                    title: title,
                    amount: amount,
                    paidByMemberId: selectedMemberId,
                    date: DateTime.now(),
                    notes: notes.isNotEmpty ? notes : null,
                    createdAt: DateTime.now(),
                  ));
                  for (final member in members) {
                    await db.insertSplit(ExpenseSplit(
                      id: _uuid.v4(),
                      expenseId: expenseId,
                      memberId: member.id,
                      shareAmount: shareAmount,
                      isSettled: member.id == selectedMemberId,
                      settledAt:
                          member.id == selectedMemberId ? DateTime.now() : null,
                    ));
                  }
                  if (context.mounted) Navigator.pop(ctx);
                }
              },
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, double> _calculateBalances(List<GroupMember> members,
      List<GroupExpense> expenses, List<ExpenseSplit> allSplits) {
    final Map<String, double> balances = {for (var m in members) m.id: 0.0};
    for (final expense in expenses) {
      final splits = allSplits.where((s) => s.expenseId == expense.id).toList();
      for (final split in splits) {
        if (!split.isSettled) {
          if (split.memberId != expense.paidByMemberId) {
            balances[expense.paidByMemberId] =
                (balances[expense.paidByMemberId] ?? 0) + split.shareAmount;
            balances[split.memberId] =
                (balances[split.memberId] ?? 0) - split.shareAmount;
          }
        }
      }
    }
    return balances;
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(dbProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.group.name,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF6A1B9A),
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(text: 'Expenses'),
            Tab(text: 'Members'),
            Tab(text: 'Balances'),
          ],
        ),
      ),
      body: StreamBuilder<List<GroupMember>>(
        stream: db.watchMembersOfGroup(widget.group.id),
        builder: (context, memberSnap) {
          final members = memberSnap.data ?? [];
          return StreamBuilder<List<GroupExpense>>(
            stream: db.watchGroupExpenses(widget.group.id),
            builder: (context, expenseSnap) {
              final expenses = expenseSnap.data ?? [];
              return TabBarView(
                controller: _tabController,
                children: [
                  // ── Tab 1: Expenses ────────────────────
                  expenses.isEmpty
                      ? const Center(child: Text('No expenses yet. Add one!'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: expenses.length,
                          itemBuilder: (context, i) {
                            final e = expenses[i];
                            final paidBy = members
                                    .where((m) => m.id == e.paidByMemberId)
                                    .map((m) => m.name)
                                    .firstOrNull ??
                                'Unknown';
                            final perPerson = members.isNotEmpty
                                ? e.amount / members.length
                                : e.amount;
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFF6A1B9A),
                                  child: Icon(Icons.receipt,
                                      color: Colors.white, size: 18),
                                ),
                                title: Text(e.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    'Paid by $paidBy • ₹${perPerson.toStringAsFixed(2)}/person\n${DateFormat.yMMMd().format(e.date)}'),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₹${e.amount.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: Color(0xFF6A1B9A)),
                                    ),
                                    Text(
                                      '${members.length} members',
                                      style: const TextStyle(
                                          fontSize: 11, color: Colors.grey),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),

                  // ── Tab 2: Members ─────────────────────
                  Column(
                    children: [
                      if (members.isNotEmpty)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.all(12),
                          padding: const EdgeInsets.symmetric(
                              vertical: 10, horizontal: 16),
                          decoration: BoxDecoration(
                            color: Colors.purple.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.purple.shade200),
                          ),
                          child: Text(
                            '${members.length} member(s) — expenses split equally',
                            style: const TextStyle(
                                color: Color(0xFF6A1B9A),
                                fontWeight: FontWeight.bold),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      Expanded(
                        child: members.isEmpty
                            ? const Center(
                                child: Text('No members yet. Add some!'))
                            : ListView.builder(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                itemCount: members.length,
                                itemBuilder: (context, i) {
                                  final m = members[i];
                                  return Card(
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        backgroundColor:
                                            const Color(0xFF6A1B9A),
                                        child: Text(
                                          m.name[0].toUpperCase(),
                                          style: const TextStyle(
                                              color: Colors.white),
                                        ),
                                      ),
                                      title: Text(m.name),
                                      subtitle: Text(m.phone ?? 'No phone'),
                                      trailing: IconButton(
                                        icon: const Icon(Icons.delete_outline,
                                            color: Colors.red),
                                        onPressed: () => _confirmDeleteMember(
                                            db, m, expenses),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF6A1B9A)),
                            onPressed: () => _showAddMemberDialog(db, expenses),
                            icon: const Icon(Icons.person_add,
                                color: Colors.white),
                            label: const Text('Add Member',
                                style: TextStyle(color: Colors.white)),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // ── Tab 3: Balances ────────────────────
                  FutureBuilder<List<ExpenseSplit>>(
                    future: Future.wait(
                            expenses.map((e) => db.getSplitsForExpense(e.id)))
                        .then((lists) => lists.expand((l) => l).toList()),
                    builder: (context, splitSnap) {
                      if (!splitSnap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final balances = _calculateBalances(
                          members, expenses, splitSnap.data!);
                      if (members.isEmpty) {
                        return const Center(
                            child: Text('Add members to see balances'));
                      }
                      final totalExpenses =
                          expenses.fold(0.0, (sum, e) => sum + e.amount);
                      return ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6A1B9A),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Total Group Expenses',
                                    style: TextStyle(
                                        color: Colors.white70, fontSize: 14)),
                                Text(
                                  '₹${totalExpenses.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text('Net Balance per Member',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(height: 8),
                          ...members.map((m) {
                            final bal = balances[m.id] ?? 0;
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: bal > 0
                                      ? Colors.green
                                      : (bal < 0 ? Colors.red : Colors.grey),
                                  child: Text(
                                    m.name[0].toUpperCase(),
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ),
                                title: Text(m.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(bal > 0
                                    ? 'Will receive ₹${bal.toStringAsFixed(2)}'
                                    : bal < 0
                                        ? 'Owes ₹${bal.abs().toStringAsFixed(2)}'
                                        : 'Settled up'),
                                trailing: Text(
                                  '${bal > 0 ? '+' : ''}₹${bal.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: bal > 0
                                        ? Colors.green
                                        : (bal < 0 ? Colors.red : Colors.grey),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      );
                    },
                  ),
                ],
              );
            },
          );
        },
      ),
      floatingActionButton: StreamBuilder<List<GroupMember>>(
        stream: db.watchMembersOfGroup(widget.group.id),
        builder: (context, snap) {
          return FloatingActionButton.extended(
            backgroundColor: const Color(0xFF6A1B9A),
            onPressed: () => _showAddExpenseDialog(db, snap.data ?? []),
            icon: const Icon(Icons.add, color: Colors.white),
            label: const Text('Add Expense',
                style: TextStyle(color: Colors.white)),
          );
        },
      ),
    );
  }
}
