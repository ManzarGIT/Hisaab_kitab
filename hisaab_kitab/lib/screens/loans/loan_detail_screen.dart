import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../../database/database.dart';
import '../../main.dart';

class LoanDetailScreen extends ConsumerStatefulWidget {
  final LoanModel loan;
  const LoanDetailScreen({super.key, required this.loan});
  @override
  ConsumerState<LoanDetailScreen> createState() => _LoanDetailScreenState();
}

class _LoanDetailScreenState extends ConsumerState<LoanDetailScreen> {
  final _uuid = const Uuid();

  double get _totalPayable {
    final days = widget.loan.dueDate.difference(widget.loan.startDate).inDays;
    final years = days / 365;
    final interest =
        widget.loan.principalAmount * widget.loan.interestRate * years / 100;
    return widget.loan.principalAmount + interest;
  }

  double _totalRepaid(List<LoanRepayment> repayments) =>
      repayments.fold(0.0, (sum, r) => sum + r.amount);

  void _showAddRepaymentDialog(AppDatabase db, double remaining) {
    double amount = 0;
    String notes = '';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Repayment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Remaining: ₹${remaining.toStringAsFixed(2)}',
                style: const TextStyle(
                    color: Colors.teal, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(labelText: 'Amount Paid (₹)'),
              keyboardType: TextInputType.number,
              onChanged: (v) => amount = double.tryParse(v) ?? 0,
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
              onChanged: (v) => notes = v,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (amount > 0) {
                await db.insertRepayment(LoanRepayment(
                  id: _uuid.v4(),
                  loanId: widget.loan.id,
                  amount: amount,
                  date: DateTime.now(),
                  notes: notes.isNotEmpty ? notes : null,
                  createdAt: DateTime.now(),
                ));
                // Update loan status
                final newRepaid = _totalRepaid([]) + amount;
                LoanStatus newStatus;
                if (newRepaid >= _totalPayable) {
                  newStatus = LoanStatus.completed;
                } else {
                  newStatus = LoanStatus.partiallyPaid;
                }
                await db.updateLoan(LoanModel(
                  id: widget.loan.id,
                  borrowerName: widget.loan.borrowerName,
                  borrowerPhone: widget.loan.borrowerPhone,
                  principalAmount: widget.loan.principalAmount,
                  interestRate: widget.loan.interestRate,
                  startDate: widget.loan.startDate,
                  dueDate: widget.loan.dueDate,
                  notes: widget.loan.notes,
                  status: newStatus,
                  createdAt: widget.loan.createdAt,
                ));
                if (context.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(dbProvider);
    final interest = _totalPayable - widget.loan.principalAmount;
    final isOverdue = widget.loan.dueDate.isBefore(DateTime.now()) &&
        widget.loan.status != LoanStatus.completed;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.loan.borrowerName}\'s Loan'),
        backgroundColor: const Color(0xFF00695C),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete Loan'),
                  content: const Text('Delete this loan and all repayments?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    ElevatedButton(
                      style:
                          ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              );
              if (confirm == true) {
                await db.deleteLoan(widget.loan.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: StreamBuilder<List<LoanRepayment>>(
        stream: db.watchLoanRepayments(widget.loan.id),
        builder: (context, snapshot) {
          final repayments = snapshot.data ?? [];
          final totalRepaid = _totalRepaid(repayments);
          final remaining =
              (_totalPayable - totalRepaid).clamp(0.0, double.infinity);
          final progress = _totalPayable > 0
              ? (totalRepaid / _totalPayable).clamp(0.0, 1.0)
              : 0.0;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ── Summary Card ─────────────────────────────
              Card(
                color: const Color(0xFF00695C),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.loan.borrowerName,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold)),
                      if (widget.loan.borrowerPhone != null)
                        Text(widget.loan.borrowerPhone!,
                            style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _infoChip('Principal',
                              '₹${widget.loan.principalAmount.toStringAsFixed(2)}'),
                          _infoChip('Interest (${widget.loan.interestRate}%)',
                              '₹${interest.toStringAsFixed(2)}'),
                          _infoChip(
                              'Total', '₹${_totalPayable.toStringAsFixed(2)}'),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // Progress bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 10,
                          backgroundColor: Colors.white24,
                          valueColor:
                              const AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Paid: ₹${totalRepaid.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13)),
                          Text('Remaining: ₹${remaining.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              if (isOverdue)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Overdue since ${DateFormat.yMMMd().format(widget.loan.dueDate)}',
                          style: const TextStyle(
                              color: Colors.red, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),

              // ── Loan Info ─────────────────────────────────
              const SizedBox(height: 16),
              const Text('Loan Details',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              _detailRow('Start Date',
                  DateFormat.yMMMd().format(widget.loan.startDate)),
              _detailRow(
                  'Due Date', DateFormat.yMMMd().format(widget.loan.dueDate)),
              _detailRow('Interest Type', 'Simple Interest'),
              if (widget.loan.notes != null)
                _detailRow('Notes', widget.loan.notes!),

              // ── Repayments ────────────────────────────────
              const SizedBox(height: 20),
              const Text('Repayment History',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              if (repayments.isEmpty)
                const Text('No repayments yet.',
                    style: TextStyle(color: Colors.grey))
              else
                ...repayments.map((r) => Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Colors.teal,
                          child: Icon(Icons.payment,
                              color: Colors.white, size: 18),
                        ),
                        title: Text('₹${r.amount.toStringAsFixed(2)}',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(DateFormat.yMMMd().format(r.date) +
                            (r.notes != null ? ' — ${r.notes}' : '')),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.red, size: 20),
                          onPressed: () => db.deleteRepayment(r.id),
                        ),
                      ),
                    )),

              const SizedBox(height: 80),
            ],
          );
        },
      ),
      floatingActionButton: widget.loan.status == LoanStatus.completed
          ? null
          : StreamBuilder<List<LoanRepayment>>(
              stream: db.watchLoanRepayments(widget.loan.id),
              builder: (context, snap) {
                final repaid = _totalRepaid(snap.data ?? []);
                final remaining =
                    (_totalPayable - repaid).clamp(0.0, double.infinity);
                return FloatingActionButton.extended(
                  backgroundColor: const Color(0xFF00695C),
                  onPressed: () => _showAddRepaymentDialog(db, remaining),
                  icon: const Icon(Icons.add, color: Colors.white),
                  label: const Text('Add Repayment',
                      style: TextStyle(color: Colors.white)),
                );
              },
            ),
    );
  }

  Widget _infoChip(String label, String value) {
    return Column(
      children: [
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 11)),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14)),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
