import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../database/database.dart';
import '../main.dart'; // To access dbProvider

class CustomerDetailScreen extends ConsumerStatefulWidget {
  final CustomerModel customer;

  const CustomerDetailScreen({super.key, required this.customer});

  @override
  ConsumerState<CustomerDetailScreen> createState() =>
      _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends ConsumerState<CustomerDetailScreen> {
  final _uuid = const Uuid();

  void _showAddTransactionDialog(
      BuildContext context, AppDatabase db, String type) {
    double amount = 0.0;
    String notes = '';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(type == 'CREDIT' ? 'You Got (Credit)' : 'You Gave (Debit)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(labelText: 'Amount (₹)'),
              keyboardType: TextInputType.number,
              onChanged: (val) => amount = double.tryParse(val) ?? 0.0,
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Notes (Optional)'),
              onChanged: (val) => notes = val,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: type == 'CREDIT' ? Colors.green : Colors.red,
            ),
            onPressed: () async {
              if (amount > 0) {
                final txn = TransactionModel(
                  id: _uuid.v4(),
                  customerId: widget.customer.id,
                  type: type,
                  amount: amount,
                  notes: notes.isNotEmpty ? notes : null,
                  date: DateTime.now(),
                  createdAt: DateTime.now(),
                  updatedAt: DateTime.now(),
                  syncStatus: SyncStatus.pendingInsert,
                );
                await db.insertTransaction(txn);
                if (context.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(dbProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.customer.name}\'s Ledger'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<List<TransactionModel>>(
        stream: db.watchCustomerTransactions(widget.customer.id),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final transactions = snapshot.data ?? [];

          double netBalance = 0;
          for (var t in transactions) {
            if (t.type == 'CREDIT') netBalance -= t.amount;
            if (t.type == 'DEBIT') netBalance += t.amount;
          }

          return Column(
            children: [
              // Balance Card
              Card(
                margin: const EdgeInsets.all(16),
                color: netBalance > 0
                    ? Colors.red.shade100
                    : (netBalance < 0
                        ? Colors.green.shade100
                        : Colors.grey.shade200),
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        netBalance > 0
                            ? 'You will give'
                            : (netBalance < 0 ? 'You will get' : 'Settled'),
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '₹${netBalance.abs().toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: netBalance > 0
                              ? Colors.red
                              : (netBalance < 0 ? Colors.green : Colors.black),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const Divider(),

              // Transactions List
              Expanded(
                child: transactions.isEmpty
                    ? const Center(child: Text('No transactions yet'))
                    : ListView.builder(
                        itemCount: transactions.length,
                        itemBuilder: (context, index) {
                          final t = transactions[index];
                          final isCredit = t.type == 'CREDIT';
                          return ListTile(
                            leading: Icon(
                              isCredit
                                  ? Icons.arrow_downward
                                  : Icons.arrow_upward,
                              color: isCredit ? Colors.green : Colors.red,
                            ),
                            title: Text('₹${t.amount.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            subtitle: Text(
                                '${DateFormat.yMMMd().format(t.date)} ${t.notes != null ? ' - ${t.notes}' : ''}'),
                            trailing: Text(
                              isCredit ? 'RECEIVED' : 'GIVEN',
                              style: TextStyle(
                                  color: isCredit ? Colors.green : Colors.red),
                            ),
                          );
                        },
                      ),
              ),

              // Bottom Action Buttons
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.add_circle, color: Colors.white),
                        label: const Text('YOU GAVE (Rs)',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            padding: const EdgeInsets.symmetric(vertical: 16)),
                        onPressed: () =>
                            _showAddTransactionDialog(context, db, 'DEBIT'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.add_circle, color: Colors.white),
                        label: const Text('YOU GOT (Rs)',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            padding: const EdgeInsets.symmetric(vertical: 16)),
                        onPressed: () =>
                            _showAddTransactionDialog(context, db, 'CREDIT'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
