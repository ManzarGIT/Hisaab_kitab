import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../../database/database.dart';
import '../../main.dart';
import 'loan_detail_screen.dart';

class LoanListScreen extends ConsumerStatefulWidget {
  const LoanListScreen({super.key});
  @override
  ConsumerState<LoanListScreen> createState() => _LoanListScreenState();
}

class _LoanListScreenState extends ConsumerState<LoanListScreen> {
  final _uuid = const Uuid();

  double _calculateTotalPayable(
    double principal,
    double rate,
    DateTime start,
    DateTime due, {
    bool isMonthly = false,
  }) {
    final days = due.difference(start).inDays;
    final effectiveYearlyRate = isMonthly ? rate * 12 : rate;
    final years = days / 365;
    final interest = principal * effectiveYearlyRate * years / 100;
    return principal + interest;
  }

  void _showAddLoanDialog(BuildContext context, AppDatabase db) {
    String borrowerName = '';
    String borrowerPhone = '';
    double principal = 0;
    double rate = 0;
    bool isMonthly = false;
    String notes = '';
    DateTime startDate = DateTime.now();
    DateTime dueDate = DateTime.now().add(const Duration(days: 30));

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Loan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  decoration: const InputDecoration(labelText: 'Borrower Name'),
                  onChanged: (v) => borrowerName = v,
                ),
                TextField(
                  decoration:
                      const InputDecoration(labelText: 'Phone (optional)'),
                  keyboardType: TextInputType.phone,
                  onChanged: (v) => borrowerPhone = v,
                ),
                TextField(
                  decoration:
                      const InputDecoration(labelText: 'Loan Amount (₹)'),
                  keyboardType: TextInputType.number,
                  onChanged: (v) {
                    setDialogState(() => principal = double.tryParse(v) ?? 0);
                  },
                ),
                const SizedBox(height: 8),

                // ── Interest Rate + Monthly/Yearly Toggle ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: InputDecoration(
                          labelText:
                              'Rate (% per ${isMonthly ? "month" : "year"})',
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (v) {
                          setDialogState(() => rate = double.tryParse(v) ?? 0);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      children: [
                        Text(
                          isMonthly ? 'Monthly' : 'Yearly',
                          style: TextStyle(
                            fontSize: 11,
                            color: isMonthly
                                ? const Color(0xFF00695C)
                                : Colors.grey,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Switch(
                          value: isMonthly,
                          activeColor: const Color(0xFF00695C),
                          onChanged: (v) => setDialogState(() => isMonthly = v),
                        ),
                      ],
                    ),
                  ],
                ),

                // ── Interest type hint ─────────────────────
                if (rate > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline,
                            size: 13, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(
                          isMonthly
                              ? '${rate}% / month = ${(rate * 12).toStringAsFixed(1)}% / year'
                              : '${rate}% / year = ${(rate / 12).toStringAsFixed(2)}% / month',
                          style:
                              const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 8),

                // ── Date Pickers ───────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        icon: const Icon(Icons.calendar_today, size: 14),
                        label: Text(
                          'Start:\n${DateFormat.yMMMd().format(startDate)}',
                          style: const TextStyle(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: ctx,
                            initialDate: startDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setDialogState(() => startDate = d);
                        },
                      ),
                    ),
                    Expanded(
                      child: TextButton.icon(
                        icon: const Icon(Icons.event, size: 14),
                        label: Text(
                          'Due:\n${DateFormat.yMMMd().format(dueDate)}',
                          style: const TextStyle(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: ctx,
                            initialDate: dueDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setDialogState(() => dueDate = d);
                        },
                      ),
                    ),
                  ],
                ),

                // ── Auto Calculation Preview ───────────────
                if (principal > 0 && rate > 0)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.teal.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Calculation Preview',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Color(0xFF00695C))),
                        const SizedBox(height: 6),
                        _previewRow(
                            'Principal', '₹${principal.toStringAsFixed(2)}'),
                        _previewRow(
                          'Interest',
                          '₹${(_calculateTotalPayable(principal, rate, startDate, dueDate, isMonthly: isMonthly) - principal).toStringAsFixed(2)}',
                        ),
                        const Divider(height: 12),
                        _previewRow(
                          'Total Payable',
                          '₹${_calculateTotalPayable(principal, rate, startDate, dueDate, isMonthly: isMonthly).toStringAsFixed(2)}',
                          bold: true,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Duration: ${dueDate.difference(startDate).inDays} days',
                          style:
                              const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 8),
                TextField(
                  decoration:
                      const InputDecoration(labelText: 'Notes (optional)'),
                  onChanged: (v) => notes = v,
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
                  backgroundColor: const Color(0xFF00695C)),
              onPressed: () async {
                if (borrowerName.isNotEmpty && principal > 0) {
                  // Always store as yearly rate internally
                  final yearlyRate = isMonthly ? rate * 12 : rate;
                  await db.insertLoan(LoanModel(
                    id: _uuid.v4(),
                    borrowerName: borrowerName,
                    borrowerPhone:
                        borrowerPhone.isNotEmpty ? borrowerPhone : null,
                    principalAmount: principal,
                    interestRate: yearlyRate,
                    startDate: startDate,
                    dueDate: dueDate,
                    notes: notes.isNotEmpty ? notes : null,
                    status: LoanStatus.active,
                    createdAt: DateTime.now(),
                  ));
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

  Widget _previewRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  color: bold ? const Color(0xFF00695C) : Colors.grey)),
          Text(value,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                  color: bold ? const Color(0xFF00695C) : Colors.black87)),
        ],
      ),
    );
  }

  Color _statusColor(LoanStatus status) {
    switch (status) {
      case LoanStatus.active:
        return Colors.blue;
      case LoanStatus.partiallyPaid:
        return Colors.orange;
      case LoanStatus.completed:
        return Colors.green;
      case LoanStatus.overdue:
        return Colors.red;
    }
  }

  String _statusLabel(LoanStatus status) {
    switch (status) {
      case LoanStatus.active:
        return 'Active';
      case LoanStatus.partiallyPaid:
        return 'Partial';
      case LoanStatus.completed:
        return 'Paid';
      case LoanStatus.overdue:
        return 'Overdue';
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(dbProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Loan Tracker',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF00695C),
      ),
      body: StreamBuilder<List<LoanModel>>(
        stream: db.watchAllLoans(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final loans = snapshot.data ?? [];

          // Auto-mark overdue
          for (final loan in loans) {
            if (loan.status == LoanStatus.active &&
                loan.dueDate.isBefore(DateTime.now())) {
              db.updateLoan(LoanModel(
                id: loan.id,
                borrowerName: loan.borrowerName,
                borrowerPhone: loan.borrowerPhone,
                principalAmount: loan.principalAmount,
                interestRate: loan.interestRate,
                startDate: loan.startDate,
                dueDate: loan.dueDate,
                notes: loan.notes,
                status: LoanStatus.overdue,
                createdAt: loan.createdAt,
              ));
            }
          }

          if (loans.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.account_balance_wallet_outlined,
                      size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No loans yet.\nTrack money you lend!',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ],
              ),
            );
          }

          final totalLent =
              loans.fold(0.0, (sum, l) => sum + l.principalAmount);

          return Column(
            children: [
              // ── Summary Banner ─────────────────────────
              Container(
                width: double.infinity,
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF00695C),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    const Text('Total Lent Out',
                        style: TextStyle(color: Colors.white70, fontSize: 14)),
                    Text(
                      '₹${totalLent.toStringAsFixed(2)}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _summaryPill(
                            '${loans.where((l) => l.status == LoanStatus.active).length} Active',
                            Colors.blue),
                        const SizedBox(width: 8),
                        _summaryPill(
                            '${loans.where((l) => l.status == LoanStatus.overdue).length} Overdue',
                            Colors.red),
                        const SizedBox(width: 8),
                        _summaryPill(
                            '${loans.where((l) => l.status == LoanStatus.completed).length} Paid',
                            Colors.green),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Loans List ─────────────────────────────
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: loans.length,
                  itemBuilder: (context, index) {
                    final loan = loans[index];
                    final totalPayable = loan.principalAmount +
                        (loan.principalAmount *
                            loan.interestRate *
                            (loan.dueDate.difference(loan.startDate).inDays /
                                365) /
                            100);
                    final isOverdue = loan.dueDate.isBefore(DateTime.now()) &&
                        loan.status != LoanStatus.completed;

                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      elevation: 2,
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(12),
                        leading: CircleAvatar(
                          backgroundColor: _statusColor(loan.status),
                          child: Text(
                            loan.borrowerName[0].toUpperCase(),
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(loan.borrowerName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color:
                                    _statusColor(loan.status).withOpacity(0.15),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                _statusLabel(loan.status),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: _statusColor(loan.status),
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                '₹${loan.principalAmount.toStringAsFixed(2)} @ ${loan.interestRate}% p.a.'),
                            Text(
                              'Due: ${DateFormat.yMMMd().format(loan.dueDate)}',
                              style: TextStyle(
                                color: isOverdue ? Colors.red : Colors.grey,
                                fontWeight: isOverdue
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '₹${totalPayable.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const Text('total payable',
                                style: TextStyle(
                                    fontSize: 11, color: Colors.grey)),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => LoanDetailScreen(loan: loan)),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF00695C),
        onPressed: () => _showAddLoanDialog(context, db),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('New Loan', style: TextStyle(color: Colors.white)),
      ),
    );
  }

  Widget _summaryPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }
}
