import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

// Logs captured from onyx-1 and a local gnodev, as in the RPC client tests.
const realmPanicLog =
    'msg:0,success:false,log:--= Error =--\nData: errors.FmtError{format:"gnomeguard: withdraw rejected: cooldown active, try again later", args:[]interface {}(nil)}\nMsg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - VM panic: gnomeguard: withdraw rejected: cooldown active, try again later\nStacktrace:\npanic: gnomeguard: withdraw rejected: cooldown active, try again later\nWithdraw at gno.land/r/g12uq5txhf3nfgw384t2ztmua8uknvrqc2vkvuzn/gnomeguard/gnomeguard.gno:456\n\n\nStack Trace:\n    0  /gnoroot/tm2/pkg/errors/errors.go:88\n    1  /gnoroot/tm2/pkg/errors/errors.go:103\n    2  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1567\n    3  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1521\n    4  /usr/local/go/src/runtime/panic.go:783\n    5  /gnoroot/gnovm/pkg/gnolang/machine.go:1891\n... 26 more lines elided,events:[]';

const outOfGasLog =
    "--= Error =--\nData: std.OutOfGasError{abciError:std.abciError{}}\nMsg Traces:\n    0  gno/tm2/pkg/std/errors.go:122 - gas used (311747) exceeds tx's gas wanted (100000) during operation: DepthSet; simulate with consensus maximum (10000000000) to get real transaction usage\nStack Trace:\n    0  gno/tm2/pkg/errors/errors.go:93\n    1  gno/tm2/pkg/std/errors.go:122\n    2  gno/tm2/pkg/sdk/auth/ante.go:107\n    3  /opt/homebrew/Cellar/go/1.27.4/libexec/src/runtime/panic.go:859\n    4  gno/tm2/pkg/store/types/gas.go:227\n    5  gno/tm2/pkg/store/types/gas.go:83\n    6  gno/tm2/pkg/store/cache/store.go:192\n    7  gno/tm2/pkg/sdk/auth/keeper.go:107\n    8  gno/tm2/pkg/sdk/bank/keeper.go:256\n    9  gno/tm2/pkg/sdk/bank/keeper.go:404\n   10  gno/tm2/pkg/sdk/bank/keeper.go:316\n... 23 more lines elided";

const undeclaredNameLog =
    '--= Error =--\nData: &errors.errorString{s:"gno.land/r/sys/users:0:0: name NoSuchFunction not declared:\\n--- preprocess stack ---\\nstack 0: package gno.land/r/sys/users:0:0\\n------------------------"}\nMsg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - VM panic: gno.land/r/sys/users:0:0: name NoSuchFunction not declared:\n--- preprocess stack ---\nstack 0: package gno.land/r/sys/users:0:0\n------------------------\nStacktrace:\n\n\nStack Trace:\n    0  /gnoroot/tm2/pkg/errors/errors.go:93\n    1  /gnoroot/tm2/pkg/errors/errors.go:103\n    2  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1578\n    3  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1527\n    4  /usr/local/go/src/runtime/panic.go:783\n... 29 more lines elided';

const packageNotFoundLog =
    '--= Error =--\nData: vm.InvalidPkgPathError{abciError:vm.abciError{}}\nMsg Traces:\n    0  /gnoroot/gno.land/pkg/sdk/vm/errors.go:89 - package not found: gno.land/r/gnoland/home\nStack Trace:\n    0  /gnoroot/tm2/pkg/errors/errors.go:93\n    1  /gnoroot/gno.land/pkg/sdk/vm/errors.go:89\n    2  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:2012\n    3  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1977\n    4  /gnoroot/gno.land/pkg/sdk/vm/handler.go:212\n    5  /gnoroot/gno.land/pkg/sdk/vm/handler.go:150\n    6  /gnoroot/tm2/pkg/sdk/baseapp.go:641\n    7  /gnoroot/tm2/pkg/sdk/baseapp.go:473\n    8  /gnoroot/tm2/pkg/bft/abci/client/local_client.go:193\n    9  /gnoroot/tm2/pkg/bft/appconn/app_conn.go:144\n   10  /gnoroot/tm2/pkg/bft/rpc/core/abci.go:31\n... 17 more lines elided';

TransactionRejectedException rejectTransaction(String log) =>
    TransactionRejectedException(
      errorType: '/abci.StringError',
      log: log,
      isIncludedInBlock: true,
      blockHeight: 1,
    );

void main() {
  group('TransactionRejectedException', () {
    test("gives a realm panic's own message as the reason", () {
      final exception = rejectTransaction(realmPanicLog);
      expect(exception.isRealmPanic, isTrue);
      expect(
        exception.reason,
        'gnomeguard: withdraw rejected: cooldown active, try again later',
      );
    });

    test("gives the node's first trace line when gas runs out", () {
      const exception = TransactionRejectedException(
        errorType: '/std.OutOfGasError',
        log: outOfGasLog,
        isIncludedInBlock: false,
      );
      expect(exception.isRealmPanic, isFalse);
      expect(
        exception.reason,
        startsWith("gas used (311747) exceeds tx's gas wanted (100000)"),
      );
    });

    test('falls back to the error type when the log has no trace', () {
      const exception = TransactionRejectedException(
        errorType: '/std.UnauthorizedError',
        log: 'unauthorized',
        isIncludedInBlock: false,
      );
      expect(exception.isRealmPanic, isFalse);
      expect(exception.reason, '/std.UnauthorizedError');
    });
  });

  group('QueryRejectedException', () {
    test('keeps only the first line of a multi-line panic', () {
      const exception = QueryRejectedException(
        errorType: '/abci.StringError',
        log: undeclaredNameLog,
      );
      expect(exception.isRealmPanic, isTrue);
      expect(
        exception.reason,
        'gno.land/r/sys/users:0:0: name NoSuchFunction not declared:',
      );
    });

    test('gives the reason for a missing package', () {
      const exception = QueryRejectedException(
        errorType: '/vm.InvalidPkgPathError',
        log: packageNotFoundLog,
      );
      expect(exception.isRealmPanic, isFalse);
      expect(exception.reason, 'package not found: gno.land/r/gnoland/home');
    });
  });
}
