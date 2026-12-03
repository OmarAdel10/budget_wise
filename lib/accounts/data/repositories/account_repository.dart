import 'dart:async';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/auth/data/repositories/auth_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AccountRepository {
  final AuthRepository authRepo;
  AccountRepository({required this.authRepo});

  /// Registered by the hydrated account Bloc before account workflows run.
  bool Function(String accountId)? hasUnpublishedBalance;
  final _contributions = <String, Completer<void>>{};
  final _writes = <String, Future<void>>{};

  void requirePublishable(String accountId) {
    if (contributionInProgress(accountId) ||
        (hasUnpublishedBalance?.call(accountId) ?? false)) {
      throw const AccountPublishDeferred();
    }
  }

  bool contributionInProgress(String accountId) =>
      _contributions.containsKey(accountId);

  Future<void>? waitForContribution(String accountId) =>
      _contributions[accountId]?.future;

  Future<T> coordinateContribution<T>(
    Iterable<String> accountIds,
    Future<T> Function() commit,
  ) async {
    final ids = accountIds.toSet();
    for (final id in ids) {
      requirePublishable(id);
      if (_writes.containsKey(id)) throw const AccountPublishDeferred();
    }
    final finished = Completer<void>();
    for (final id in ids) {
      _contributions[id] = finished;
    }
    try {
      return await commit();
    } finally {
      for (final id in ids) {
        _contributions.remove(id);
      }
      finished.complete();
    }
  }

  Future<void> _write(String id, Future<void> Function() write) async {
    requirePublishable(id);
    final uid = authRepo.currentUser?.uid;
    final previous = _writes[id];
    final current = Future<void>.value(previous)
        .then<void>((_) {}, onError: (Object _, StackTrace _) {})
        .then((_) {
          if (uid == null || authRepo.currentUser?.uid != uid) {
            throw StateError('Account authentication changed before sync');
          }
          requirePublishable(id);
          return write();
        });
    _writes[id] = current;
    try {
      await current;
    } finally {
      if (identical(_writes[id], current)) _writes.remove(id);
    }
  }

  CollectionReference<AccountModel> getAccountCollection() => FirebaseFirestore
      .instance
      .collection('accounts')
      .withConverter<AccountModel>(
        fromFirestore: (snapshot, options) =>
            AccountModel.fromMap(snapshot.data()!),
        toFirestore: (accountModel, options) => accountModel.toMap(),
      );

  Future<void> addAccount(AccountModel model) => _write(model.id, () async {
    final user = authRepo.currentUser;
    if (user == null || model.userId != user.uid) {
      throw ArgumentError('Account userId does not match authenticated user');
    }
    final CollectionReference<AccountModel> collection = getAccountCollection();
    final DocumentReference<AccountModel> doc = collection.doc(model.id);
    await doc.set(model.copyWith(isSynced: true));
  });

  Future<void> updateAccountUpdatedAt(String accountId, DateTime newDate) =>
      _write(accountId, () async {
        final user = authRepo.currentUser;
        if (user == null) {
          throw ArgumentError('No authenticated user');
        }
        final CollectionReference<AccountModel> collection =
            getAccountCollection();
        final querySnapshot = await collection
            .where('id', isEqualTo: accountId)
            .where('userId', isEqualTo: user.uid)
            .get();
        if (authRepo.currentUser?.uid != user.uid) {
          throw StateError('Account authentication changed during sync');
        }
        requirePublishable(accountId);
        for (final doc in querySnapshot.docs) {
          await doc.reference.update({'updatedAt': newDate.toIso8601String()});
        }
      });

  Future<List<AccountModel>> fetchAllAccounts() async {
    final CollectionReference<AccountModel> collection = getAccountCollection();
    final user = authRepo.currentUser;

    if (user != null) {
      final querySnapShot = await collection
          .where('userId', isEqualTo: user.uid)
          .get();
      return querySnapShot.docs.map((doc) => doc.data()).toList();
    }
    return [];
  }

  Future<void> deleteAccount(String accountId) => _write(accountId, () async {
    final user = authRepo.currentUser;
    if (user == null) {
      throw ArgumentError('No authenticated user');
    }
    final CollectionReference<AccountModel> collection = getAccountCollection();
    final docSnapshot = await collection.doc(accountId).get();
    if (!docSnapshot.exists || docSnapshot.data()!.userId != user.uid) {
      throw ArgumentError('Account not found or not owned by current user');
    }
    if (authRepo.currentUser?.uid != user.uid) {
      throw StateError('Account authentication changed during sync');
    }
    requirePublishable(accountId);
    await collection.doc(accountId).delete();
  });
}

class AccountPublishDeferred implements Exception {
  const AccountPublishDeferred();
}
