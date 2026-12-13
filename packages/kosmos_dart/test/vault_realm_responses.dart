// Raw JSON-RPC responses from onyx-1 (rpc.onyx.testnets.gno.land), captured
// on Dec 9, 2026, from the vault realm
// gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1, for the
// public gnodev test1 address (TEST ONLY), which has a vault there.
//
// The send simulations are a vault Deposit and Withdraw of 1 ugnot by
// test1, first with each call's max_deposit at 1 ugnot, then with the
// Withdraw's raised to the 103700 ugnot the chain asked for. The open
// simulations are an OpenVault by a throwaway address holding 0.01 GNOT,
// with max_deposit at 1 ugnot and then at 345000 ugnot.
//
// The rendered pages were captured on Dec 13, 2026 through
// rpc.apollo-validator.eu/gnoland-onyx. The one with withdrawals waiting
// comes from a local gnodev chain, with the addresses and amounts replaced.

import 'dart:convert';

const sendCappedAt1Response = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": "CtcDCqYBChEvYWJjaS5TdHJpbmdFcnJvchKQAQqNAXN0b3JhZ2UgZGVwb3NpdCBwcm9jZXNzaW5nIGVuY291bnRlcmVkIG9uZSBvciBtb3JlIGVycm9yczogbm90IGVub3VnaCBkZXBvc2l0IHRvIGNvdmVyIHRoZSBzdG9yYWdlIHVzYWdlOiByZXF1aXJlcyAxMDM3MDB1Z25vdCBmb3IgMTAzNyBieXRlcxICCgoijgJtc2c6MCxzdWNjZXNzOnRydWUsbG9nOixldmVudHM6W10KbXNnOjEsc3VjY2VzczpmYWxzZSxsb2c6JmZtdC53cmFwRXJyb3J7bXNnOiJzdG9yYWdlIGRlcG9zaXQgcHJvY2Vzc2luZyBlbmNvdW50ZXJlZCBvbmUgb3IgbW9yZSBlcnJvcnM6IG5vdCBlbm91Z2ggZGVwb3NpdCB0byBjb3ZlciB0aGUgc3RvcmFnZSB1c2FnZTogcmVxdWlyZXMgMTAzNzAwdWdub3QgZm9yIDEwMzcgYnl0ZXMiLCBlcnI6KCplcnJvcnMuam9pbkVycm9yKSgweGMyMWRkNWU3NTApfSxldmVudHM6W10qFwp2bS52ZXJzaW9uPXYxLjguMS1yYy4xEID4gq0WGPSA3QY=",
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const sendCappedAsRequiredResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": "CqMDEgQKCgoKGnMKEy9iYW5rLlRyYW5zZmVyRXZlbnQSXAooZzFqZzhtdHV0dTlraGhmd2M0bnhtdWhjcGZ0ZjBwYWpkaGZ2c3FmNRIoZzFkMzdoZGZyNXBueXZ0c2tnZWx0azl1enp6ZGU0amEzejVwemF3YxoGMXVnbm90GnMKEy9iYW5rLlRyYW5zZmVyRXZlbnQSXAooZzFkMzdoZGZyNXBueXZ0c2tnZWx0azl1enp6ZGU0amEzejVwemF3YxIoZzF5ZjJsbHJ1cWNsank4NjMydXE5d2p4dXJmd3kzMGNlemo3Nmw3cRoGMXVnbm90GmkKFy90bS5TdG9yYWdlRGVwb3NpdEV2ZW50Ek4ImhASCzEwMzcwMHVnbm90Gjxnbm8ubGFuZC9yL2cxNnB0MHgzMGMwaDA0cjQyaG51Mzd1d3JwcnI3cW11NjdlZHNlemcvdmF1bHQvdjEiQ21zZzowLHN1Y2Nlc3M6dHJ1ZSxsb2c6LGV2ZW50czpbXQptc2c6MSxzdWNjZXNzOnRydWUsbG9nOixldmVudHM6W10qAQoQgPiCrRYYwuOCBw==",
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const openVaultCappedAt1Response = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": "CrADCqYBChEvYWJjaS5TdHJpbmdFcnJvchKQAQqNAXN0b3JhZ2UgZGVwb3NpdCBwcm9jZXNzaW5nIGVuY291bnRlcmVkIG9uZSBvciBtb3JlIGVycm9yczogbm90IGVub3VnaCBkZXBvc2l0IHRvIGNvdmVyIHRoZSBzdG9yYWdlIHVzYWdlOiByZXF1aXJlcyAzNDQ1MDB1Z25vdCBmb3IgMzQ0NSBieXRlcyLsAW1zZzowLHN1Y2Nlc3M6ZmFsc2UsbG9nOiZmbXQud3JhcEVycm9ye21zZzoic3RvcmFnZSBkZXBvc2l0IHByb2Nlc3NpbmcgZW5jb3VudGVyZWQgb25lIG9yIG1vcmUgZXJyb3JzOiBub3QgZW5vdWdoIGRlcG9zaXQgdG8gY292ZXIgdGhlIHN0b3JhZ2UgdXNhZ2U6IHJlcXVpcmVzIDM0NDUwMHVnbm90IGZvciAzNDQ1IGJ5dGVzIiwgZXJyOigqZXJyb3JzLmpvaW5FcnJvcikoMHhjMjE5ZmEwMTk4KX0sZXZlbnRzOltdKhZ2bS52ZXJzaW9uPXYxLjguMS1yYy4xEID4gq0WGMLOsgQ=",
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const openVaultUnaffordableResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": "CrIFCqcCChEvYWJjaS5TdHJpbmdFcnJvchKRAgqOAnN0b3JhZ2UgZGVwb3NpdCBwcm9jZXNzaW5nIGVuY291bnRlcmVkIG9uZSBvciBtb3JlIGVycm9yczogbG9ja1N0b3JhZ2VEZXBvc2l0IGZhaWxlZCBmb3IgcmVhbG0gZ25vLmxhbmQvci9nMTZwdDB4MzBjMGgwNHI0MmhudTM3dXdycHJyN3FtdTY3ZWRzZXpnL3ZhdWx0L3YxOiB1bmFibGUgdG8gdHJhbnNmZXIgZGVwb3NpdCBnbm8ubGFuZC9yL2cxNnB0MHgzMGMwaDA0cjQyaG51Mzd1d3JwcnI3cW11NjdlZHNlemcvdmF1bHQvdjEsIGluc3VmZmljaWVudCBjb2lucyBlcnJvciLtAm1zZzowLHN1Y2Nlc3M6ZmFsc2UsbG9nOiZmbXQud3JhcEVycm9ye21zZzoic3RvcmFnZSBkZXBvc2l0IHByb2Nlc3NpbmcgZW5jb3VudGVyZWQgb25lIG9yIG1vcmUgZXJyb3JzOiBsb2NrU3RvcmFnZURlcG9zaXQgZmFpbGVkIGZvciByZWFsbSBnbm8ubGFuZC9yL2cxNnB0MHgzMGMwaDA0cjQyaG51Mzd1d3JwcnI3cW11NjdlZHNlemcvdmF1bHQvdjE6IHVuYWJsZSB0byB0cmFuc2ZlciBkZXBvc2l0IGduby5sYW5kL3IvZzE2cHQweDMwYzBoMDRyNDJobnUzN3V3cnBycjdxbXU2N2Vkc2V6Zy92YXVsdC92MSwgaW5zdWZmaWNpZW50IGNvaW5zIGVycm9yIiwgZXJyOigqZXJyb3JzLmpvaW5FcnJvcikoMHhjMjFiNjY1NWE4KX0sZXZlbnRzOltdKhZ2bS52ZXJzaW9uPXYxLjguMS1yYy4xEID4gq0WGKbPsgQ=",
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const vaultBalanceResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "KDAgaW50NjQp",
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const vaultRemainingDailyLimitResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "KDkyODk5OTAgaW50NjQp",
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const vaultNotFoundResponse = r'''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": {
          "@type": "/abci.StringError",
          "value": "vault: this address has no vault"
        },
        "Data": null,
        "Events": null,
        "Log": "--= Error =--\nData: errors.FmtError{format:\"vault: this address has no vault\", args:[]interface {}(nil)}\nMsg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - VM panic: vault: this address has no vault\nStacktrace:\npanic: vault: this address has no vault\nfindVault at gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1/vault.gno:52\nBalanceInUgnot at gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1/api.gno:139\n\n\nStack Trace:\n    0  /gnoroot/tm2/pkg/errors/errors.go:88\n    1  /gnoroot/tm2/pkg/errors/errors.go:103\n    2  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1567\n    3  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1527\n    4  /usr/local/go/src/runtime/panic.go:783\n... 29 more lines elided",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const renderedVaultResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "IyBWYXVsdCBvZiBnMWpnOG10dXR1OWtoaGZ3YzRueG11aGNwZnRmMHBhamRoZnZzcWY1Cgp8IEZpZWxkIHwgVmFsdWUgfAp8IC0tLSB8IC0tLSB8CnwgR3VhcmRpYW4gfCBnMTZwdDB4MzBjMGgwNHI0MmhudTM3dXdycHJyN3FtdTY3ZWRzZXpnIHwKfCBCYWxhbmNlIHwgMCB1Z25vdCB8CnwgRGFpbHkgbGltaXQgfCAxMDAwMDAwMCB1Z25vdCB8CnwgTGVmdCBpbiB0aGUgbGFzdCAyNCBob3VycyB8IDEwMDAwMDAwIHVnbm90IHwKCiMjIFdpdGhkcmF3YWxzIHdhaXRpbmcgZm9yIHRoZSBndWFyZGlhbgoKTm9uZS4KCiMjIFJ1bGUgY2hhbmdlIHdhaXRpbmcgZm9yIHRoZSBndWFyZGlhbgoKTm9uZS4K",
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const renderedVaultNotFoundResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "IyBWYXVsdCBub3QgZm91bmQKClRoaXMgYWRkcmVzcyBoYXMgbm8gdmF1bHQuCg==",
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const renderedVaultWithPendingWithdrawals = '''
# Vault of g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5

| Field | Value |
| --- | --- |
| Guardian | g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg |
| Balance | 94000000 ugnot |
| Daily limit | 10000000 ugnot |
| Left in the last 24 hours | 4000000 ugnot |

## Withdrawals waiting for the guardian

| Id | Recipient | Amount | Requested |
| --- | --- | --- | --- |
| 1 | g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj | 50000000 ugnot | 2026-12-13T20:48:39Z |
| 3 | g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg | 12500000 ugnot | 2026-12-13T20:48:41Z |

## Rule change waiting for the guardian

None.
''';

/// The node's answer to a vm/qrender that returns [markdown].
String encodeRenderResponse(String markdown) => jsonEncode({
  'jsonrpc': '2.0',
  'id': 1,
  'result': {
    'response': {
      'ResponseBase': {
        'Error': null,
        'Data': base64.encode(utf8.encode(markdown)),
      },
    },
  },
});
