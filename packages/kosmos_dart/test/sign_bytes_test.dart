import 'dart:convert';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

// Expected sign bytes are what gnokey v1.8.0 signs for the same transaction
// (gnokey maketx, then gnokey sign), signed by the gnodev test1 key.
const signerAddress = 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5';
const recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';
const vaultPackagePath = 'gno.land/r/gnowt/vault/v1';

void main() {
  group('buildSignBytes', () {
    test('matches gnokey for a MsgSend', () {
      const transaction = Transaction(
        messages: [
          MsgSend(
            fromAddress: signerAddress,
            toAddress: recipientAddress,
            amountInUgnot: 1000000,
          ),
        ],
        fee: TransactionFee(gasWanted: 100000, gasFeeInUgnot: 1000000),
      );

      final signBytes = buildSignBytes(
        transaction,
        chainId: 'dev',
        accountNumber: 7,
        sequence: 3,
      );

      expect(
        utf8.decode(signBytes),
        '{"account_number":"7","chain_id":"dev","fee":{"amount":[{"amount":"1000000","denom":"ugnot"}],"gas":"100000"},"memo":"","msgs":[{"@type":"/bank.MsgSend","amount":"1000000ugnot","from_address":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","to_address":"g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj"}],"sequence":"3"}',
      );
    });

    test('matches gnokey for a MsgCall with arguments', () {
      const transaction = Transaction(
        messages: [
          MsgCall(
            callerAddress: signerAddress,
            packagePath: vaultPackagePath,
            functionName: 'Withdraw',
            arguments: [recipientAddress, '2500000'],
          ),
        ],
        fee: TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1000000),
      );

      final signBytes = buildSignBytes(
        transaction,
        chainId: 'onyx-1',
        accountNumber: 123456,
        sequence: 42,
      );

      expect(
        utf8.decode(signBytes),
        '{"account_number":"123456","chain_id":"onyx-1","fee":{"amount":[{"amount":"1000000","denom":"ugnot"}],"gas":"2000000"},"memo":"","msgs":[{"@type":"/vm.m_call","args":["g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj","2500000"],"caller":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","func":"Withdraw","max_deposit":"","pkg_path":"gno.land/r/gnowt/vault/v1","send":""}],"sequence":"42"}',
      );
    });

    test('matches gnokey for a MsgCall that caps its storage deposit', () {
      const transaction = Transaction(
        messages: [
          MsgCall(
            callerAddress: signerAddress,
            packagePath: vaultPackagePath,
            functionName: 'Withdraw',
            arguments: [recipientAddress, '2500000'],
            maxDepositInUgnot: 134200,
          ),
        ],
        fee: TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1000000),
      );

      final signBytes = buildSignBytes(
        transaction,
        chainId: 'onyx-1',
        accountNumber: 123456,
        sequence: 44,
      );

      expect(
        utf8.decode(signBytes),
        '{"account_number":"123456","chain_id":"onyx-1","fee":{"amount":[{"amount":"1000000","denom":"ugnot"}],"gas":"2000000"},"memo":"","msgs":[{"@type":"/vm.m_call","args":["g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj","2500000"],"caller":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","func":"Withdraw","max_deposit":"134200ugnot","pkg_path":"gno.land/r/gnowt/vault/v1","send":""}],"sequence":"44"}',
      );
    });

    test('matches gnokey for a MsgCall that sends ugnot with a memo', () {
      const transaction = Transaction(
        messages: [
          MsgCall(
            callerAddress: signerAddress,
            packagePath: vaultPackagePath,
            functionName: 'Deposit',
            sendInUgnot: 5000000,
          ),
        ],
        fee: TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1000000),
        memo: 'café "quoted" <tag> & ✓',
      );

      final signBytes = buildSignBytes(
        transaction,
        chainId: 'onyx-1',
        accountNumber: 123456,
        sequence: 43,
      );

      expect(
        utf8.decode(signBytes),
        r'{"account_number":"123456","chain_id":"onyx-1","fee":{"amount":[{"amount":"1000000","denom":"ugnot"}],"gas":"2000000"},"memo":"café \"quoted\" \u003ctag\u003e \u0026 ✓","msgs":[{"@type":"/vm.m_call","caller":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","func":"Deposit","max_deposit":"","pkg_path":"gno.land/r/gnowt/vault/v1","send":"5000000ugnot"}],"sequence":"43"}',
      );
    });

    test('escapes control characters in strings the way gnokey does', () {
      const transaction = Transaction(
        messages: [
          MsgCall(
            callerAddress: signerAddress,
            packagePath: vaultPackagePath,
            functionName: 'Withdraw',
            arguments: ['line\nbreak', '<a&b>'],
          ),
        ],
        fee: TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1),
        memo: 'tab\tnewline\nback\bfeed\fone\x01sep\u2028end',
      );

      final signBytes = buildSignBytes(
        transaction,
        chainId: 'dev',
        accountNumber: 0,
        sequence: 0,
      );

      expect(
        utf8.decode(signBytes),
        r'{"account_number":"0","chain_id":"dev","fee":{"amount":[{"amount":"1","denom":"ugnot"}],"gas":"2000000"},"memo":"tab\tnewline\nback\bfeed\fone\u0001sep\u2028end","msgs":[{"@type":"/vm.m_call","args":["line\nbreak","\u003ca\u0026b\u003e"],"caller":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","func":"Withdraw","max_deposit":"","pkg_path":"gno.land/r/gnowt/vault/v1","send":""}],"sequence":"0"}',
      );
    });
  });
}
