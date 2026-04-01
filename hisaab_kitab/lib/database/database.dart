import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

part 'database.g.dart';

enum SyncStatus { synced, pendingInsert, pendingUpdate, pendingDelete }

enum LoanStatus { active, partiallyPaid, completed, overdue }

// ── Existing Tables ────────────────────────────────────────────

@DataClassName('CustomerModel')
class Customers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get syncStatus => intEnum<SyncStatus>()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TransactionModel')
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get customerId => text()();
  TextColumn get type => text()();
  RealColumn get amount => real()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get date => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get syncStatus => intEnum<SyncStatus>()();
  @override
  Set<Column> get primaryKey => {id};
}

// ── Feature 1: Group Contri Tables ────────────────────────────

@DataClassName('ContriGroup')
class ContriGroups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GroupMember')
class GroupMembers extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GroupExpense')
class GroupExpenses extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text()();
  TextColumn get title => text()();
  RealColumn get amount => real()();
  TextColumn get paidByMemberId => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ExpenseSplit')
class ExpenseSplits extends Table {
  TextColumn get id => text()();
  TextColumn get expenseId => text()();
  TextColumn get memberId => text()();
  RealColumn get shareAmount => real()();
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
  DateTimeColumn get settledAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

// ── Feature 2: Loan Tables ─────────────────────────────────────

@DataClassName('LoanModel')
class Loans extends Table {
  TextColumn get id => text()();
  TextColumn get borrowerName => text()();
  TextColumn get borrowerPhone => text().nullable()();
  RealColumn get principalAmount => real()();
  RealColumn get interestRate => real()();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get dueDate => dateTime()();
  TextColumn get notes => text().nullable()();
  IntColumn get status => intEnum<LoanStatus>()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('LoanRepayment')
class LoanRepayments extends Table {
  TextColumn get id => text()();
  TextColumn get loanId => text()();
  RealColumn get amount => real()();
  DateTimeColumn get date => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

// ── Database Class ─────────────────────────────────────────────

@DriftDatabase(tables: [
  Customers,
  Transactions,
  ContriGroups,
  GroupMembers,
  GroupExpenses,
  ExpenseSplits,
  Loans,
  LoanRepayments,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(contriGroups);
            await m.createTable(groupMembers);
            await m.createTable(groupExpenses);
            await m.createTable(expenseSplits);
            await m.createTable(loans);
            await m.createTable(loanRepayments);
          }
        },
      );

  // ── Customer Queries ───────────────────────────────────────
  Stream<List<CustomerModel>> watchAllCustomers() => select(customers).watch();

  Future<List<CustomerModel>> getAllCustomers() => select(customers).get();

  Future<int> insertCustomer(CustomerModel c) =>
      into(customers).insert(c, mode: InsertMode.insertOrReplace);

  Future<bool> updateCustomer(CustomerModel c) => update(customers).replace(c);

  Future<int> deleteCustomer(String id) =>
      (delete(customers)..where((c) => c.id.equals(id))).go();

  Stream<List<CustomerModel>> searchCustomers(String query) {
    return (select(customers)
          ..where((c) =>
              c.name.lower().like('%${query.toLowerCase()}%') |
              c.phone.lower().like('%${query.toLowerCase()}%')))
        .watch();
  }

  // ── Transaction Queries ────────────────────────────────────
  Stream<List<TransactionModel>> watchCustomerTransactions(String customerId) {
    return (select(transactions)
          ..where((t) => t.customerId.equals(customerId))
          ..orderBy([
            (t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)
          ]))
        .watch();
  }

  Future<int> insertTransaction(TransactionModel t) =>
      into(transactions).insert(t, mode: InsertMode.insertOrReplace);

  Future<bool> updateTransaction(TransactionModel t) =>
      update(transactions).replace(t);

  Future<int> deleteTransaction(String id) =>
      (delete(transactions)..where((t) => t.id.equals(id))).go();

  // ── Contri Group Queries ───────────────────────────────────
  Stream<List<ContriGroup>> watchAllGroups() => select(contriGroups).watch();

  Future<int> insertGroup(ContriGroup g) =>
      into(contriGroups).insert(g, mode: InsertMode.insertOrReplace);

  Future<int> deleteGroup(String id) =>
      (delete(contriGroups)..where((g) => g.id.equals(id))).go();

  // Get members — used by stream (UI) and Future (recalculation)
  Future<List<GroupMember>> getMembersOfGroup(String groupId) =>
      (select(groupMembers)..where((m) => m.groupId.equals(groupId))).get();

  Stream<List<GroupMember>> watchMembersOfGroup(String groupId) =>
      (select(groupMembers)..where((m) => m.groupId.equals(groupId))).watch();

  Future<int> insertMember(GroupMember m) =>
      into(groupMembers).insert(m, mode: InsertMode.insertOrReplace);

  Future<int> deleteMember(String id) =>
      (delete(groupMembers)..where((m) => m.id.equals(id))).go();

  // Get expenses — used by stream (UI) and Future (recalculation)
  Stream<List<GroupExpense>> watchGroupExpenses(String groupId) =>
      (select(groupExpenses)
            ..where((e) => e.groupId.equals(groupId))
            ..orderBy([
              (e) => OrderingTerm(expression: e.date, mode: OrderingMode.desc)
            ]))
          .watch();

  // ★ THIS IS THE KEY METHOD for recalculation ★
  Future<List<GroupExpense>> getExpensesForGroup(String groupId) =>
      (select(groupExpenses)..where((e) => e.groupId.equals(groupId))).get();

  Future<int> insertExpense(GroupExpense e) =>
      into(groupExpenses).insert(e, mode: InsertMode.insertOrReplace);

  Future<int> deleteExpense(String id) =>
      (delete(groupExpenses)..where((e) => e.id.equals(id))).go();

  Future<List<ExpenseSplit>> getSplitsForExpense(String expenseId) =>
      (select(expenseSplits)..where((s) => s.expenseId.equals(expenseId)))
          .get();

  Future<List<ExpenseSplit>> getSplitsForMember(String memberId) =>
      (select(expenseSplits)..where((s) => s.memberId.equals(memberId))).get();

  Future<int> insertSplit(ExpenseSplit s) =>
      into(expenseSplits).insert(s, mode: InsertMode.insertOrReplace);

  // ★ THIS IS THE KEY METHOD for clearing old splits ★
  Future<void> deleteAllSplitsForExpense(String expenseId) =>
      (delete(expenseSplits)..where((s) => s.expenseId.equals(expenseId))).go();

  Future<void> markSplitSettled(String splitId) async {
    await (update(expenseSplits)..where((s) => s.id.equals(splitId)))
        .write(ExpenseSplitsCompanion(
      isSettled: const Value(true),
      settledAt: Value(DateTime.now()),
    ));
  }

  // ── Loan Queries ───────────────────────────────────────────
  Stream<List<LoanModel>> watchAllLoans() => select(loans).watch();

  Future<int> insertLoan(LoanModel l) =>
      into(loans).insert(l, mode: InsertMode.insertOrReplace);

  Future<bool> updateLoan(LoanModel l) => update(loans).replace(l);

  Future<int> deleteLoan(String id) =>
      (delete(loans)..where((l) => l.id.equals(id))).go();

  Stream<List<LoanRepayment>> watchLoanRepayments(String loanId) =>
      (select(loanRepayments)
            ..where((r) => r.loanId.equals(loanId))
            ..orderBy([
              (r) => OrderingTerm(expression: r.date, mode: OrderingMode.desc)
            ]))
          .watch();

  Future<int> insertRepayment(LoanRepayment r) =>
      into(loanRepayments).insert(r, mode: InsertMode.insertOrReplace);

  Future<int> deleteRepayment(String id) =>
      (delete(loanRepayments)..where((r) => r.id.equals(id))).go();

  Future<void> clearAll() async {
    await delete(customers).go();
    await delete(transactions).go();
    await delete(contriGroups).go();
    await delete(groupMembers).go();
    await delete(groupExpenses).go();
    await delete(expenseSplits).go();
    await delete(loans).go();
    await delete(loanRepayments).go();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'hisaabkitab.sqlite'));
    if (Platform.isAndroid) {
      final cacheDir = await getTemporaryDirectory();
      sqlite3.tempDirectory = cacheDir.path;
    }
    return NativeDatabase.createInBackground(file, logStatements: false);
  });
}
