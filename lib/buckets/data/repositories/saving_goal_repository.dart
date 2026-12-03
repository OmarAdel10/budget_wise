import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/data/repositories/account_repository.dart';
import 'package:budget_wise/buckets/data/models/saving_goal_model.dart';
import 'package:budget_wise/auth/data/repositories/auth_repository.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/data/repositories/transaction_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:uuid/uuid.dart';

class SavingGoalRepository {
  final AuthRepository authRepo;
  final AccountRepository accountRepo;
  final TransactionRepository transactionRepo;

  const SavingGoalRepository({
    required this.authRepo,
    required this.accountRepo,
    required this.transactionRepo,
  });

  CollectionReference<SavingGoalModel> getSavingGoalsCollection() =>
      FirebaseFirestore.instance
          .collection('savings')
          .withConverter<SavingGoalModel>(
            fromFirestore: (snapshot, options) =>
                SavingGoalModel.fromMap(snapshot.data()!),
            toFirestore: (savingGoalModel, options) => savingGoalModel.toMap(),
          );

  Future<void> addSavingGoal(SavingGoalModel model) async {
    final CollectionReference<SavingGoalModel> collection =
        getSavingGoalsCollection();
    final DocumentReference<SavingGoalModel> doc = collection.doc(model.id);
    await doc.set(model);
  }

  Future<SavingGoalModel> createGoalWithAccount(SavingGoalModel model) async {
    // 1. Create the Saving Account
    final savingAccount = AccountModel(
      id: const Uuid().v4(),
      userId: model.userId,
      accountType: AccountType.saving,
      title: '${model.name} (Saving)',
      accountIcon: PhosphorIconsBold.tipJar,
      initialBalance: 0.0,
      balance: 0.0,
      currency: model.currency,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isSynced: false,
    );

    await accountRepo.addAccount(savingAccount);

    // 2. Add Saving Goal with the linked account ID
    final finalModel = model.copyWith(savingAccountId: savingAccount.id);
    await addSavingGoal(finalModel);
    return finalModel;
  }

  Future<List<SavingGoalModel>> bulkCreateGoalsWithAccounts(
    List<SavingGoalModel> models,
  ) async {
    final createdGoals = <SavingGoalModel>[];

    for (final model in models) {
      createdGoals.add(await createGoalWithAccount(model));
    }

    return createdGoals;
  }

  Future<List<SavingGoalModel>> fetchAllSavingGoals() async {
    final CollectionReference<SavingGoalModel> collection =
        getSavingGoalsCollection();
    final user = authRepo.currentUser;

    if (user != null) {
      final querySnapShot = await collection
          .where('userId', isEqualTo: user.uid)
          .get();
      return querySnapShot.docs.map((doc) => doc.data()).toList();
    }
    return [];
  }

  Future<void> updateSavingGoal(SavingGoalModel model) async {
    final CollectionReference<SavingGoalModel> collection =
        getSavingGoalsCollection();
    await collection.doc(model.id).update(model.toMap());
  }

  Future<void> deleteSavingGoal(String goalId) async {
    final CollectionReference<SavingGoalModel> collection =
        getSavingGoalsCollection();
    await collection.doc(goalId).delete();
  }

  Future<void> processContribution({
    required SavingGoalModel goal,
    required int day,
    required double amount,
    required AccountModel sourceAccount,
    required AccountModel savingAccount,
    required Future<void> Function(List<AccountModel>) applyAccounts,
  }) async {
    final now = DateTime.now();

    // 1. Create Expense Transaction from Source
    final expenseTrans = TransactionModel(
      id: const Uuid().v4(),
      userId: goal.userId,
      type: TransactionType.expense,
      description: 'Saving Contribution: ${goal.name}',
      transactionAmount: amount,
      transactionCurrency: goal.currency,
      categoryId: 'saving_contribution', // Special category ID
      accountId: sourceAccount.id,
      transactionDate: now,
      createdAt: now,
      updatedAt: now,
    );

    // 2. Create Income Transaction to Saving Account
    final incomeTrans = TransactionModel(
      id: const Uuid().v4(),
      userId: goal.userId,
      type: TransactionType.income,
      description: 'Saving Contribution: ${goal.name}',
      transactionAmount: amount,
      transactionCurrency: goal.currency,
      categoryId: 'saving_contribution',
      accountId: savingAccount.id,
      transactionDate: now,
      createdAt: now,
      updatedAt: now,
    );

    if (sourceAccount.id == savingAccount.id) {
      throw StateError('The contribution requires two distinct accounts');
    }
    await accountRepo.coordinateContribution(
      [sourceAccount.id, savingAccount.id],
      () async {
        final accounts = accountRepo.getAccountCollection();
        final transactions = transactionRepo.getTransactionsCollection();
        final goalRef = getSavingGoalsCollection().doc(goal.id);
        final sourceRef = accounts.doc(sourceAccount.id);
        final savingRef = accounts.doc(savingAccount.id);
        final updated = await FirebaseFirestore.instance.runTransaction((
          operation,
        ) async {
          final savedGoal = (await operation.get(goalRef)).data();
          final source = (await operation.get(sourceRef)).data();
          final destination = (await operation.get(savingRef)).data();
          if (authRepo.currentUser?.uid != goal.userId ||
              savedGoal == null ||
              savedGoal.userId != goal.userId ||
              savedGoal.sourceAccountId != sourceAccount.id ||
              savedGoal.savingAccountId != savingAccount.id ||
              source == null ||
              destination == null ||
              source.userId != goal.userId ||
              destination.userId != goal.userId ||
              source.currency != sourceAccount.currency ||
              destination.currency != savingAccount.currency) {
            throw StateError('The contribution account or owner changed');
          }
          if (savedGoal.completedDays.contains(day)) return <AccountModel>[];
          if (!amount.isFinite ||
              amount <= 0 ||
              source.balance < amount ||
              amount != savedGoal.getAmountForDay(day) ||
              source.updatedAt != sourceAccount.updatedAt ||
              destination.updatedAt != savingAccount.updatedAt) {
            throw StateError(
              'Refresh balances before retrying the contribution',
            );
          }
          final revision = [now, source.updatedAt, destination.updatedAt]
              .reduce((a, b) => a.isAfter(b) ? a : b)
              .add(const Duration(microseconds: 1));
          final debited = source.copyWith(
            balance: source.balance - amount,
            updatedAt: revision,
            isSynced: true,
          );
          final credited = destination.copyWith(
            balance: destination.balance + amount,
            updatedAt: revision,
            isSynced: true,
          );
          operation.set(sourceRef, debited);
          operation.set(savingRef, credited);
          operation.set(
            transactions.doc(expenseTrans.id),
            expenseTrans.copyWith(isSynced: true),
          );
          operation.set(
            transactions.doc(incomeTrans.id),
            incomeTrans.copyWith(isSynced: true),
          );
          operation.set(
            goalRef,
            savedGoal.copyWith(
              currentAmount: savedGoal.currentAmount + amount,
              completedDays: [...savedGoal.completedDays, day],
              contributionDates: {...savedGoal.contributionDates, day: now},
              updatedAt: revision,
            ),
          );
          return [debited, credited];
        });
        if (updated.isNotEmpty) await applyAccounts(updated);
      },
    );
  }

  Future<void> updateContribution(
    String goalId,
    double newAmount,
    List<int> completedDays,
    Map<int, DateTime> contributionDates,
    Map<int, double> customAmounts,
    DateTime updatedAt,
  ) async {
    final CollectionReference<SavingGoalModel> collection =
        getSavingGoalsCollection();
    await collection.doc(goalId).update({
      'currentAmount': newAmount,
      'completedDays': completedDays,
      'contributionDates': contributionDates.map(
        (k, v) => MapEntry(k.toString(), v.toIso8601String()),
      ),
      'customAmounts': customAmounts.map((k, v) => MapEntry(k.toString(), v)),
      'updatedAt': updatedAt.toIso8601String(),
    });
  }
}
