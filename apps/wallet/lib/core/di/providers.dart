import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/features/transfers/data_source/transfer_history_client.dart';
import 'package:wallet/services/public_key_storage.dart';

final seedStoreProvider = Provider<GnowtStore>((_) => GnowtStore());

final publicKeyStorageProvider = Provider<PublicKeyStorage>(
  (_) => PublicKeyStorage(SharedPreferencesAsync()),
);

final rpcClientProvider = Provider<GnoRpcClient>(
  (_) => GnoRpcClient(Uri.parse(Env.rpcUrl)),
);

final transferHistoryClientProvider = Provider<TransferHistoryClient>(
  (_) => TransferHistoryClient(Uri.parse(Env.indexerUrl)),
);
