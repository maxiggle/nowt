import 'package:test/test.dart';

import 'gno_rpc_client_test.dart' show createClientAnsweringWith;

// The raw JSON-RPC response of onyx-1 (rpc.onyx.testnets.gno.land), captured
// with curl on Dec 3, 2026.
const statusResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "node_info": {
      "version_set": [
        {
          "Name": "abci",
          "Version": "v1.0.0-rc.0",
          "Optional": false
        },
        {
          "Name": "app",
          "Version": "",
          "Optional": false
        },
        {
          "Name": "bft",
          "Version": "v1.0.0-rc.0",
          "Optional": false
        },
        {
          "Name": "blockchain",
          "Version": "v1.0.0-rc.0",
          "Optional": false
        },
        {
          "Name": "p2p",
          "Version": "v1.0.0-rc.0",
          "Optional": false
        }
      ],
      "net_address": "g1cn66an4pkee7lmudcm9u87svsushwu0xtlmx44@0.0.0.0:26656",
      "network": "onyx-1",
      "software": "",
      "version": "v1.0.0-rc.0",
      "channels": "QCAhIiMwUA==",
      "moniker": "gno-core-rpc-public-i-0838c7c94bcfbd428",
      "other": {
        "tx_index": "off",
        "rpc_address": "tcp://0.0.0.0:26657"
      }
    },
    "sync_info": {
      "latest_block_hash": "b1BjOn4eb/jSeyYXle4nray49itKGklrjWeu4aSvWIM=",
      "latest_app_hash": "9oKhUF4lMAroq8lLcfdZ8Y5MzqitmiGysR6fH9lI5BE=",
      "latest_block_height": "1598897",
      "latest_block_time": "2026-12-03T15:32:49.963110418Z",
      "catching_up": false
    },
    "validator_info": {
      "address": "g1t4yyanshh7uxtephg0hqu64l5g0n98zk5dx9s6",
      "pub_key": {
        "@type": "/tm.PubKeyEd25519",
        "value": "GA9N+Cun4l2IH6vx97xL1Gg56Z5CMvhpfOkfxSrUj9I="
      },
      "voting_power": "0"
    },
    "build_version": "v1.8.1-rc.1"
  }
}
''';

void main() {
  group('fetchNodeStatus', () {
    test('calls the status method', () async {
      final (client, requestBodies) = createClientAnsweringWith(statusResponse);

      await client.fetchNodeStatus();

      expect(requestBodies.single['method'], 'status');
    });

    test('returns the chain id and latest block', () async {
      final (client, _) = createClientAnsweringWith(statusResponse);

      final nodeStatus = await client.fetchNodeStatus();

      expect(nodeStatus.chainId, 'onyx-1');
      expect(nodeStatus.latestBlockHeight, 1598897);
      expect(
        nodeStatus.latestBlockTime,
        DateTime.utc(2026, 12, 3, 15, 32, 49, 963, 110),
      );
    });
  });
}
