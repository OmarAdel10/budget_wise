import 'dart:async';

import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps legacy local ownership independent of the editable display profile.
class LocalLedgerOwner {
  static const _preferenceKey = 'local_ledger_owner_id';

  const LocalLedgerOwner(this.id);

  final String id;

  factory LocalLedgerOwner.restore(SharedPreferences prefs, Storage storage) {
    final saved = prefs.getString(_preferenceKey);
    if (saved != null) return LocalLedgerOwner(saved);

    final snapshot = storage.read('AccountBloc');
    final accounts = snapshot is Map ? snapshot['accountsList'] : null;
    final owners = <String>{};
    final defaultOwners = <String>{};
    if (accounts is List) {
      for (final account in accounts.whereType<Map>()) {
        final owner = account['userId'];
        if (owner is! String) continue;
        owners.add(owner);
        if (account['isDefault'] == true) defaultOwners.add(owner);
      }
    }
    final id = defaultOwners.singleOrNull ?? owners.singleOrNull ?? '';
    unawaited(prefs.setString(_preferenceKey, id));
    return LocalLedgerOwner(id);
  }
}
