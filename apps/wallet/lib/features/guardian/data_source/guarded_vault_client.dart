import 'package:http/http.dart' as http;
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/network/indexer_query.dart';

const _maximumVaultCount = 100;

// Without the message type the indexer also returns every transaction whose
// messages it cannot read.
const _guardedVaultsQuery =
    '''
query GuardedVaults(\$guardianAddress: String!) {
  getTransactions(
    where: {
      success: {eq: true}
      messages: {
        typeUrl: {eq: "exec"}
        value: {MsgCall: {
          pkg_path: {eq: "${Env.vaultPackagePath}"}
          func: {eq: "OpenVault"}
          args_at: {index: {eq: 0}, value: {eq: \$guardianAddress}}
        }}
      }
    }
    order: {heightAndIndex: DESC}
    limit: $_maximumVaultCount
  ) {
    messages { value { ... on MsgCall { caller func } } }
  }
}''';

/// Finds the vaults that name an address as their guardian. The realm keeps
/// them by owner only, so they are found by the calls that opened them.
class GuardedVaultClient {
  GuardedVaultClient(this._indexerUrl, {http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final Uri _indexerUrl;
  final http.Client _httpClient;

  /// The owners of the latest [_maximumVaultCount] vaults opened with
  /// [guardianAddress] as their guardian.
  ///
  /// Throws [IndexerException] if the indexer does not answer.
  Future<Set<String>> fetchGuardedVaultOwners(String guardianAddress) async {
    final answer = await queryIndexer(
      _indexerUrl,
      _guardedVaultsQuery,
      httpClient: _httpClient,
      variables: {'guardianAddress': guardianAddress},
    );
    // The indexer answers null, not an empty list, when nothing matches.
    final transactions = answer['getTransactions'] as List<Object?>? ?? [];
    return {
      for (final transaction in transactions.cast<Map<String, Object?>>())
        for (final message
            in (transaction['messages']! as List<Object?>)
                .cast<Map<String, Object?>>())
          if (message['value'] case {
            'func': 'OpenVault',
            'caller': final String ownerAddress,
          })
            ownerAddress,
    };
  }
}
