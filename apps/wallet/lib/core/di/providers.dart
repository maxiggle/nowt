import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/features/gnot_price/data_source/gnot_price_client.dart';
import 'package:wallet/features/gnot_price/data_source/gnot_price_storage.dart';
import 'package:wallet/features/transfers/data_source/transfer_history_client.dart';
import 'package:wallet/services/backup_file_picker.dart';
import 'package:wallet/services/backup_record_storage.dart';
import 'package:wallet/services/public_key_storage.dart';

final seedStoreProvider = Provider<GnowtStore>((_) => GnowtStore());

final publicKeyStorageProvider = Provider<PublicKeyStorage>(
  (_) => PublicKeyStorage(SharedPreferencesAsync()),
);

final backupFilePickerProvider = Provider<BackupFilePicker>(
  (_) => BackupFilePicker(),
);

final backupRecordStorageProvider = Provider<BackupRecordStorage>(
  (_) => BackupRecordStorage(SharedPreferencesAsync()),
);

final rpcClientProvider = Provider<GnoRpcClient>(
  (_) => GnoRpcClient(Uri.parse(Env.rpcUrl)),
);

final transferHistoryClientProvider = Provider<TransferHistoryClient>(
  (_) => TransferHistoryClient(Uri.parse(Env.indexerUrl)),
);

final gnotPriceClientProvider = Provider<GnotPriceClient>(
  (_) => GnotPriceClient(),
);

final gnotPriceStorageProvider = Provider<GnotPriceStorage>(
  (_) => GnotPriceStorage(SharedPreferencesAsync()),
);
