import 'dart:convert';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'gno_rpc_client_test.dart' show createClientAnsweringWith;

// Raw JSON-RPC responses from onyx-1 (rpc.onyx.testnets.gno.land), captured
// with curl on Dec 3, 2026, for the r/sys/users realm.
// gno.land/r/gnoland/home is not deployed on onyx-1.
const evaluateBoolResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "KHRydWUgYm9vbCk=",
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

const evaluateUndeclaredNameResponse = r'''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": {
          "@type": "/abci.StringError",
          "value": "gno.land/r/sys/users:0:0: name NoSuchFunction not declared:\n--- preprocess stack ---\nstack 0: package gno.land/r/sys/users:0:0\n------------------------"
        },
        "Data": null,
        "Events": null,
        "Log": "--= Error =--\nData: \u0026errors.errorString{s:\"gno.land/r/sys/users:0:0: name NoSuchFunction not declared:\\n--- preprocess stack ---\\nstack 0: package gno.land/r/sys/users:0:0\\n------------------------\"}\nMsg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - VM panic: gno.land/r/sys/users:0:0: name NoSuchFunction not declared:\n--- preprocess stack ---\nstack 0: package gno.land/r/sys/users:0:0\n------------------------\nStacktrace:\n\n\nStack Trace:\n    0  /gnoroot/tm2/pkg/errors/errors.go:93\n    1  /gnoroot/tm2/pkg/errors/errors.go:103\n    2  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1578\n    3  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1527\n    4  /usr/local/go/src/runtime/panic.go:783\n... 29 more lines elided",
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

const renderUsersResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "IyByL3N5cy91c2VycwoKYHIvc3lzL3VzZXJzYCBpcyBhIHN5c3RlbSByZWFsbSBmb3IgbWFuYWdpbmcgdXNlciByZWdpc3RyYXRpb25zLgoKVXNlciByZWdpc3RyYXRpb24gaXMgbWFuYWdlZCB0aHJvdWdoIHdoaXRlbGlzdGVkIGNvbnRyb2xsZXIgcmVhbG1zLgoKLS0tCgojIyBTdGF0cwoKVG90YWwgdW5pcXVlIGFkZHJlc3NlcyByZWdpc3RlcmVkOiAqKjkyKioKClRvdGFsIHVuaXF1ZSBuYW1lcyByZWdpc3RlcmVkOiAqKjkyKioKCg==",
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

const renderMissingPackageResponse = r'''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": {
          "@type": "/vm.InvalidPkgPathError"
        },
        "Data": null,
        "Events": null,
        "Log": "--= Error =--\nData: vm.InvalidPkgPathError{abciError:vm.abciError{}}\nMsg Traces:\n    0  /gnoroot/gno.land/pkg/sdk/vm/errors.go:89 - package not found: gno.land/r/gnoland/home\nStack Trace:\n    0  /gnoroot/tm2/pkg/errors/errors.go:93\n    1  /gnoroot/gno.land/pkg/sdk/vm/errors.go:89\n    2  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:2012\n    3  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1977\n    4  /gnoroot/gno.land/pkg/sdk/vm/handler.go:212\n    5  /gnoroot/gno.land/pkg/sdk/vm/handler.go:150\n    6  /gnoroot/tm2/pkg/sdk/baseapp.go:641\n    7  /gnoroot/tm2/pkg/sdk/baseapp.go:473\n    8  /gnoroot/tm2/pkg/bft/abci/client/local_client.go:193\n    9  /gnoroot/tm2/pkg/bft/appconn/app_conn.go:144\n   10  /gnoroot/tm2/pkg/bft/rpc/core/abci.go:31\n... 17 more lines elided",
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

const functionsResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "W3siRnVuY05hbWUiOiJBZGRDb250cm9sbGVyQXRHZW5lc2lzIiwiUGFyYW1zIjpbeyJOYW1lIjoiLmFyZ18wIiwiVHlwZSI6ImludGVyZmFjZSB7LnNlYWwgZnVuYygpOyBBZGRyZXNzIGZ1bmMoKSAudXZlcnNlLmFkZHJlc3M7IElzQ29kZSBmdW5jKCkgYm9vbDsgSXNDdXJyZW50IGZ1bmMoKSBib29sOyBJc0VwaGVtZXJhbCBmdW5jKCkgYm9vbDsgSXNVc2VyIGZ1bmMoKSBib29sOyBJc1VzZXJDYWxsIGZ1bmMoKSBib29sOyBJc1VzZXJSdW4gZnVuYygpIGJvb2w7IFBrZ1BhdGggZnVuYygpIHN0cmluZzsgUHJldmlvdXMgZnVuYygpIC51dmVyc2UucmVhbG07IFN0cmluZyBmdW5jKCkgc3RyaW5nOyBTdWIgZnVuYyhzdHJpbmcpIC51dmVyc2UucmVhbG07IFN1YnBhdGggZnVuYygpIHN0cmluZ30iLCJWYWx1ZSI6IiJ9LHsiTmFtZSI6ImFkZHIiLCJUeXBlIjoic3RyaW5nIiwiVmFsdWUiOiIifV0sIlJlc3VsdHMiOm51bGx9LHsiRnVuY05hbWUiOiJQcm9wb3NlTmV3Q29udHJvbGxlciIsIlBhcmFtcyI6W3siTmFtZSI6ImN1ciIsIlR5cGUiOiJpbnRlcmZhY2Ugey5zZWFsIGZ1bmMoKTsgQWRkcmVzcyBmdW5jKCkgLnV2ZXJzZS5hZGRyZXNzOyBJc0NvZGUgZnVuYygpIGJvb2w7IElzQ3VycmVudCBmdW5jKCkgYm9vbDsgSXNFcGhlbWVyYWwgZnVuYygpIGJvb2w7IElzVXNlciBmdW5jKCkgYm9vbDsgSXNVc2VyQ2FsbCBmdW5jKCkgYm9vbDsgSXNVc2VyUnVuIGZ1bmMoKSBib29sOyBQa2dQYXRoIGZ1bmMoKSBzdHJpbmc7IFByZXZpb3VzIGZ1bmMoKSAudXZlcnNlLnJlYWxtOyBTdHJpbmcgZnVuYygpIHN0cmluZzsgU3ViIGZ1bmMoc3RyaW5nKSAudXZlcnNlLnJlYWxtOyBTdWJwYXRoIGZ1bmMoKSBzdHJpbmd9IiwiVmFsdWUiOiIifSx7Ik5hbWUiOiJhZGRyIiwiVHlwZSI6InN0cmluZyIsIlZhbHVlIjoiIn1dLCJSZXN1bHRzIjpbeyJOYW1lIjoiLnJlcy4wIiwiVHlwZSI6InN0cnVjdHt0aXRsZSBzdHJpbmc7IGRlc2NyaXB0aW9uIHN0cmluZzsgZXhlY3V0b3IgZ25vLmxhbmQvci9nb3YvZGFvLkV4ZWN1dG9yOyBmaWx0ZXIgZ25vLmxhbmQvci9nb3YvZGFvLkZpbHRlcn0iLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6IlByb3Bvc2VDb250cm9sbGVyUmVtb3ZhbCIsIlBhcmFtcyI6W3siTmFtZSI6ImN1ciIsIlR5cGUiOiJpbnRlcmZhY2Ugey5zZWFsIGZ1bmMoKTsgQWRkcmVzcyBmdW5jKCkgLnV2ZXJzZS5hZGRyZXNzOyBJc0NvZGUgZnVuYygpIGJvb2w7IElzQ3VycmVudCBmdW5jKCkgYm9vbDsgSXNFcGhlbWVyYWwgZnVuYygpIGJvb2w7IElzVXNlciBmdW5jKCkgYm9vbDsgSXNVc2VyQ2FsbCBmdW5jKCkgYm9vbDsgSXNVc2VyUnVuIGZ1bmMoKSBib29sOyBQa2dQYXRoIGZ1bmMoKSBzdHJpbmc7IFByZXZpb3VzIGZ1bmMoKSAudXZlcnNlLnJlYWxtOyBTdHJpbmcgZnVuYygpIHN0cmluZzsgU3ViIGZ1bmMoc3RyaW5nKSAudXZlcnNlLnJlYWxtOyBTdWJwYXRoIGZ1bmMoKSBzdHJpbmd9IiwiVmFsdWUiOiIifSx7Ik5hbWUiOiJhZGRyIiwiVHlwZSI6InN0cmluZyIsIlZhbHVlIjoiIn1dLCJSZXN1bHRzIjpbeyJOYW1lIjoiLnJlcy4wIiwiVHlwZSI6InN0cnVjdHt0aXRsZSBzdHJpbmc7IGRlc2NyaXB0aW9uIHN0cmluZzsgZXhlY3V0b3IgZ25vLmxhbmQvci9nb3YvZGFvLkV4ZWN1dG9yOyBmaWx0ZXIgZ25vLmxhbmQvci9nb3YvZGFvLkZpbHRlcn0iLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6IlByb3Bvc2VDb250cm9sbGVyQWRkaXRpb25BbmRSZW1vdmFsIiwiUGFyYW1zIjpbeyJOYW1lIjoiY3VyIiwiVHlwZSI6ImludGVyZmFjZSB7LnNlYWwgZnVuYygpOyBBZGRyZXNzIGZ1bmMoKSAudXZlcnNlLmFkZHJlc3M7IElzQ29kZSBmdW5jKCkgYm9vbDsgSXNDdXJyZW50IGZ1bmMoKSBib29sOyBJc0VwaGVtZXJhbCBmdW5jKCkgYm9vbDsgSXNVc2VyIGZ1bmMoKSBib29sOyBJc1VzZXJDYWxsIGZ1bmMoKSBib29sOyBJc1VzZXJSdW4gZnVuYygpIGJvb2w7IFBrZ1BhdGggZnVuYygpIHN0cmluZzsgUHJldmlvdXMgZnVuYygpIC51dmVyc2UucmVhbG07IFN0cmluZyBmdW5jKCkgc3RyaW5nOyBTdWIgZnVuYyhzdHJpbmcpIC51dmVyc2UucmVhbG07IFN1YnBhdGggZnVuYygpIHN0cmluZ30iLCJWYWx1ZSI6IiJ9LHsiTmFtZSI6InRvQWRkIiwiVHlwZSI6InN0cmluZyIsIlZhbHVlIjoiIn0seyJOYW1lIjoidG9SZW1vdmUiLCJUeXBlIjoic3RyaW5nIiwiVmFsdWUiOiIifV0sIlJlc3VsdHMiOlt7Ik5hbWUiOiIucmVzLjAiLCJUeXBlIjoic3RydWN0e3RpdGxlIHN0cmluZzsgZGVzY3JpcHRpb24gc3RyaW5nOyBleGVjdXRvciBnbm8ubGFuZC9yL2dvdi9kYW8uRXhlY3V0b3I7IGZpbHRlciBnbm8ubGFuZC9yL2dvdi9kYW8uRmlsdGVyfSIsIlZhbHVlIjoiIn1dfSx7IkZ1bmNOYW1lIjoiUHJvcG9zZVJlZ2lzdGVyVXNlciIsIlBhcmFtcyI6W3siTmFtZSI6ImN1ciIsIlR5cGUiOiJpbnRlcmZhY2Ugey5zZWFsIGZ1bmMoKTsgQWRkcmVzcyBmdW5jKCkgLnV2ZXJzZS5hZGRyZXNzOyBJc0NvZGUgZnVuYygpIGJvb2w7IElzQ3VycmVudCBmdW5jKCkgYm9vbDsgSXNFcGhlbWVyYWwgZnVuYygpIGJvb2w7IElzVXNlciBmdW5jKCkgYm9vbDsgSXNVc2VyQ2FsbCBmdW5jKCkgYm9vbDsgSXNVc2VyUnVuIGZ1bmMoKSBib29sOyBQa2dQYXRoIGZ1bmMoKSBzdHJpbmc7IFByZXZpb3VzIGZ1bmMoKSAudXZlcnNlLnJlYWxtOyBTdHJpbmcgZnVuYygpIHN0cmluZzsgU3ViIGZ1bmMoc3RyaW5nKSAudXZlcnNlLnJlYWxtOyBTdWJwYXRoIGZ1bmMoKSBzdHJpbmd9IiwiVmFsdWUiOiIifSx7Ik5hbWUiOiJuYW1lIiwiVHlwZSI6InN0cmluZyIsIlZhbHVlIjoiIn0seyJOYW1lIjoiYWRkciIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiJzdHJ1Y3R7dGl0bGUgc3RyaW5nOyBkZXNjcmlwdGlvbiBzdHJpbmc7IGV4ZWN1dG9yIGduby5sYW5kL3IvZ292L2Rhby5FeGVjdXRvcjsgZmlsdGVyIGduby5sYW5kL3IvZ292L2Rhby5GaWx0ZXJ9IiwiVmFsdWUiOiIifV19LHsiRnVuY05hbWUiOiJQcm9wb3NlVXBkYXRlTmFtZSIsIlBhcmFtcyI6W3siTmFtZSI6ImN1ciIsIlR5cGUiOiJpbnRlcmZhY2Ugey5zZWFsIGZ1bmMoKTsgQWRkcmVzcyBmdW5jKCkgLnV2ZXJzZS5hZGRyZXNzOyBJc0NvZGUgZnVuYygpIGJvb2w7IElzQ3VycmVudCBmdW5jKCkgYm9vbDsgSXNFcGhlbWVyYWwgZnVuYygpIGJvb2w7IElzVXNlciBmdW5jKCkgYm9vbDsgSXNVc2VyQ2FsbCBmdW5jKCkgYm9vbDsgSXNVc2VyUnVuIGZ1bmMoKSBib29sOyBQa2dQYXRoIGZ1bmMoKSBzdHJpbmc7IFByZXZpb3VzIGZ1bmMoKSAudXZlcnNlLnJlYWxtOyBTdHJpbmcgZnVuYygpIHN0cmluZzsgU3ViIGZ1bmMoc3RyaW5nKSAudXZlcnNlLnJlYWxtOyBTdWJwYXRoIGZ1bmMoKSBzdHJpbmd9IiwiVmFsdWUiOiIifSx7Ik5hbWUiOiJhZGRyIiwiVHlwZSI6InN0cmluZyIsIlZhbHVlIjoiIn0seyJOYW1lIjoibmV3TmFtZSIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiJzdHJ1Y3R7dGl0bGUgc3RyaW5nOyBkZXNjcmlwdGlvbiBzdHJpbmc7IGV4ZWN1dG9yIGduby5sYW5kL3IvZ292L2Rhby5FeGVjdXRvcjsgZmlsdGVyIGduby5sYW5kL3IvZ292L2Rhby5GaWx0ZXJ9IiwiVmFsdWUiOiIifV19LHsiRnVuY05hbWUiOiJQcm9wb3NlRGVsZXRlVXNlciIsIlBhcmFtcyI6W3siTmFtZSI6ImN1ciIsIlR5cGUiOiJpbnRlcmZhY2Ugey5zZWFsIGZ1bmMoKTsgQWRkcmVzcyBmdW5jKCkgLnV2ZXJzZS5hZGRyZXNzOyBJc0NvZGUgZnVuYygpIGJvb2w7IElzQ3VycmVudCBmdW5jKCkgYm9vbDsgSXNFcGhlbWVyYWwgZnVuYygpIGJvb2w7IElzVXNlciBmdW5jKCkgYm9vbDsgSXNVc2VyQ2FsbCBmdW5jKCkgYm9vbDsgSXNVc2VyUnVuIGZ1bmMoKSBib29sOyBQa2dQYXRoIGZ1bmMoKSBzdHJpbmc7IFByZXZpb3VzIGZ1bmMoKSAudXZlcnNlLnJlYWxtOyBTdHJpbmcgZnVuYygpIHN0cmluZzsgU3ViIGZ1bmMoc3RyaW5nKSAudXZlcnNlLnJlYWxtOyBTdWJwYXRoIGZ1bmMoKSBzdHJpbmd9IiwiVmFsdWUiOiIifSx7Ik5hbWUiOiJhZGRyIiwiVHlwZSI6InN0cmluZyIsIlZhbHVlIjoiIn1dLCJSZXN1bHRzIjpbeyJOYW1lIjoiLnJlcy4wIiwiVHlwZSI6InN0cnVjdHt0aXRsZSBzdHJpbmc7IGRlc2NyaXB0aW9uIHN0cmluZzsgZXhlY3V0b3IgZ25vLmxhbmQvci9nb3YvZGFvLkV4ZWN1dG9yOyBmaWx0ZXIgZ25vLmxhbmQvci9nb3YvZGFvLkZpbHRlcn0iLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6IklzQ29udHJvbGxlciIsIlBhcmFtcyI6W3siTmFtZSI6ImFkZHIiLCJUeXBlIjoic3RyaW5nIiwiVmFsdWUiOiIifV0sIlJlc3VsdHMiOlt7Ik5hbWUiOiIucmVzLjAiLCJUeXBlIjoiYm9vbCIsIlZhbHVlIjoiIn1dfSx7IkZ1bmNOYW1lIjoiQ29udHJvbGxlcnMiLCJQYXJhbXMiOm51bGwsIlJlc3VsdHMiOlt7Ik5hbWUiOiIucmVzLjAiLCJUeXBlIjoiW10udXZlcnNlLmFkZHJlc3MiLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6IklzTmFtZVRha2VuIiwiUGFyYW1zIjpbeyJOYW1lIjoibmFtZSIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiJib29sIiwiVmFsdWUiOiIifV19LHsiRnVuY05hbWUiOiJJc0Nhbm9uaWNhbFRha2VuIiwiUGFyYW1zIjpbeyJOYW1lIjoibmFtZSIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6ImV4aXN0aW5nIiwiVHlwZSI6InN0cmluZyIsIlZhbHVlIjoiIn0seyJOYW1lIjoidGFrZW4iLCJUeXBlIjoiYm9vbCIsIlZhbHVlIjoiIn1dfSx7IkZ1bmNOYW1lIjoiQ2Fub25pY2FsaXplIiwiUGFyYW1zIjpbeyJOYW1lIjoibmFtZSIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6Ik5ld0Vyck5vdFdoaXRlbGlzdGVkIiwiUGFyYW1zIjpbeyJOYW1lIjoiLmFyZ18wIiwiVHlwZSI6ImludCIsIlZhbHVlIjoiIn0seyJOYW1lIjoiY2FsbGVyIiwiVHlwZSI6ImludGVyZmFjZSB7LnNlYWwgZnVuYygpOyBBZGRyZXNzIGZ1bmMoKSAudXZlcnNlLmFkZHJlc3M7IElzQ29kZSBmdW5jKCkgYm9vbDsgSXNDdXJyZW50IGZ1bmMoKSBib29sOyBJc0VwaGVtZXJhbCBmdW5jKCkgYm9vbDsgSXNVc2VyIGZ1bmMoKSBib29sOyBJc1VzZXJDYWxsIGZ1bmMoKSBib29sOyBJc1VzZXJSdW4gZnVuYygpIGJvb2w7IFBrZ1BhdGggZnVuYygpIHN0cmluZzsgUHJldmlvdXMgZnVuYygpIC51dmVyc2UucmVhbG07IFN0cmluZyBmdW5jKCkgc3RyaW5nOyBTdWIgZnVuYyhzdHJpbmcpIC51dmVyc2UucmVhbG07IFN1YnBhdGggZnVuYygpIHN0cmluZ30iLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiJzdHJ1Y3R7Q2FsbGVyIHN0cmluZ30iLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6IlJlbmRlciIsIlBhcmFtcyI6W3siTmFtZSI6Ii5hcmdfMCIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6IlJlZ2lzdGVyVXNlciIsIlBhcmFtcyI6W3siTmFtZSI6ImN1ciIsIlR5cGUiOiJpbnRlcmZhY2Ugey5zZWFsIGZ1bmMoKTsgQWRkcmVzcyBmdW5jKCkgLnV2ZXJzZS5hZGRyZXNzOyBJc0NvZGUgZnVuYygpIGJvb2w7IElzQ3VycmVudCBmdW5jKCkgYm9vbDsgSXNFcGhlbWVyYWwgZnVuYygpIGJvb2w7IElzVXNlciBmdW5jKCkgYm9vbDsgSXNVc2VyQ2FsbCBmdW5jKCkgYm9vbDsgSXNVc2VyUnVuIGZ1bmMoKSBib29sOyBQa2dQYXRoIGZ1bmMoKSBzdHJpbmc7IFByZXZpb3VzIGZ1bmMoKSAudXZlcnNlLnJlYWxtOyBTdHJpbmcgZnVuYygpIHN0cmluZzsgU3ViIGZ1bmMoc3RyaW5nKSAudXZlcnNlLnJlYWxtOyBTdWJwYXRoIGZ1bmMoKSBzdHJpbmd9IiwiVmFsdWUiOiIifSx7Ik5hbWUiOiJuYW1lIiwiVHlwZSI6InN0cmluZyIsIlZhbHVlIjoiIn0seyJOYW1lIjoiYWRkcmVzc19YWFgiLCJUeXBlIjoic3RyaW5nIiwiVmFsdWUiOiIifV0sIlJlc3VsdHMiOlt7Ik5hbWUiOiIucmVzLjAiLCJUeXBlIjoiaW50ZXJmYWNlIHtFcnJvciBmdW5jKCkgc3RyaW5nfSIsIlZhbHVlIjoiIn1dfSx7IkZ1bmNOYW1lIjoiUmVnaXN0ZXJVc2VySWdub3JlQ2Fub25pY2FsIiwiUGFyYW1zIjpbeyJOYW1lIjoiY3VyIiwiVHlwZSI6ImludGVyZmFjZSB7LnNlYWwgZnVuYygpOyBBZGRyZXNzIGZ1bmMoKSAudXZlcnNlLmFkZHJlc3M7IElzQ29kZSBmdW5jKCkgYm9vbDsgSXNDdXJyZW50IGZ1bmMoKSBib29sOyBJc0VwaGVtZXJhbCBmdW5jKCkgYm9vbDsgSXNVc2VyIGZ1bmMoKSBib29sOyBJc1VzZXJDYWxsIGZ1bmMoKSBib29sOyBJc1VzZXJSdW4gZnVuYygpIGJvb2w7IFBrZ1BhdGggZnVuYygpIHN0cmluZzsgUHJldmlvdXMgZnVuYygpIC51dmVyc2UucmVhbG07IFN0cmluZyBmdW5jKCkgc3RyaW5nOyBTdWIgZnVuYyhzdHJpbmcpIC51dmVyc2UucmVhbG07IFN1YnBhdGggZnVuYygpIHN0cmluZ30iLCJWYWx1ZSI6IiJ9LHsiTmFtZSI6Im5hbWUiLCJUeXBlIjoic3RyaW5nIiwiVmFsdWUiOiIifSx7Ik5hbWUiOiJhZGRyZXNzX1hYWCIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiJpbnRlcmZhY2Uge0Vycm9yIGZ1bmMoKSBzdHJpbmd9IiwiVmFsdWUiOiIifV19LHsiRnVuY05hbWUiOiJSZXNvbHZlTmFtZSIsIlBhcmFtcyI6W3siTmFtZSI6Im5hbWUiLCJUeXBlIjoic3RyaW5nIiwiVmFsdWUiOiIifV0sIlJlc3VsdHMiOlt7Ik5hbWUiOiJkYXRhIiwiVHlwZSI6Iipnbm8ubGFuZC9yL3N5cy91c2Vycy5Vc2VyRGF0YSIsIlZhbHVlIjoiIn0seyJOYW1lIjoiaXNDdXJyZW50IiwiVHlwZSI6ImJvb2wiLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6IlJlc29sdmVBZGRyZXNzIiwiUGFyYW1zIjpbeyJOYW1lIjoiYWRkciIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiIqZ25vLmxhbmQvci9zeXMvdXNlcnMuVXNlckRhdGEiLCJWYWx1ZSI6IiJ9XX0seyJGdW5jTmFtZSI6IlJlc29sdmVBbnkiLCJQYXJhbXMiOlt7Ik5hbWUiOiJpbnB1dCIsIlR5cGUiOiJzdHJpbmciLCJWYWx1ZSI6IiJ9XSwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiIqZ25vLmxhbmQvci9zeXMvdXNlcnMuVXNlckRhdGEiLCJWYWx1ZSI6IiJ9LHsiTmFtZSI6Ii5yZXMuMSIsIlR5cGUiOiJib29sIiwiVmFsdWUiOiIifV19LHsiRnVuY05hbWUiOiJHZXRSZWFkb25seUFkZHJTdG9yZSIsIlBhcmFtcyI6bnVsbCwiUmVzdWx0cyI6W3siTmFtZSI6Ii5yZXMuMCIsIlR5cGUiOiIqZ25vLmxhbmQvcC9udC9icHRyZWUvcm90cmVlL3YwLlJlYWRPbmx5VHJlZSIsIlZhbHVlIjoiIn1dfSx7IkZ1bmNOYW1lIjoiR2V0UmVhZE9ubHlOYW1lU3RvcmUiLCJQYXJhbXMiOm51bGwsIlJlc3VsdHMiOlt7Ik5hbWUiOiIucmVzLjAiLCJUeXBlIjoiKmduby5sYW5kL3AvbnQvYnB0cmVlL3JvdHJlZS92MC5SZWFkT25seVRyZWUiLCJWYWx1ZSI6IiJ9XX1d",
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

const usersPackagePath = 'gno.land/r/sys/users';

Map<String, Object?> decodeQueryParameters(Map<String, Object?> requestBody) {
  final parameters = requestBody['params']! as Map<String, Object?>;
  return {
    'path': parameters['path'],
    'data': utf8.decode(base64.decode(parameters['data']! as String)),
  };
}

Matcher throwsQueryRejected(String errorType) => throwsA(
  isA<QueryRejectedException>().having(
    (exception) => exception.errorType,
    'errorType',
    errorType,
  ),
);

void main() {
  group('renderRealm', () {
    test('sends vm/qrender with the package path and render path', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        renderUsersResponse,
      );

      await client.renderRealm(usersPackagePath, path: 'alice');

      expect(decodeQueryParameters(requestBodies.single), {
        'path': 'vm/qrender',
        'data': 'gno.land/r/sys/users:alice',
      });
    });

    test('returns the Markdown the realm renders', () async {
      final (client, _) = createClientAnsweringWith(renderUsersResponse);

      final markdown = await client.renderRealm(usersPackagePath);

      expect(markdown, startsWith('# r/sys/users\n'));
      expect(markdown, contains('Total unique names registered: **92**'));
    });

    test('throws QueryRejectedException for a missing package', () {
      final (client, _) = createClientAnsweringWith(
        renderMissingPackageResponse,
      );

      expect(
        client.renderRealm('gno.land/r/gnoland/home'),
        throwsQueryRejected('/vm.InvalidPkgPathError'),
      );
    });
  });

  group('evaluateRealmExpression', () {
    test('sends vm/qeval with the package path and expression', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        evaluateBoolResponse,
      );

      await client.evaluateRealmExpression(
        usersPackagePath,
        'IsNameTaken("test1")',
      );

      expect(decodeQueryParameters(requestBodies.single), {
        'path': 'vm/qeval',
        'data': 'gno.land/r/sys/users.IsNameTaken("test1")',
      });
    });

    test('returns the result in Gno text form', () async {
      final (client, _) = createClientAnsweringWith(evaluateBoolResponse);

      expect(
        await client.evaluateRealmExpression(
          usersPackagePath,
          'IsNameTaken("test1")',
        ),
        '(true bool)',
      );
    });

    test('throws QueryRejectedException when it does not compile', () {
      final (client, _) = createClientAnsweringWith(
        evaluateUndeclaredNameResponse,
      );

      expect(
        client.evaluateRealmExpression(usersPackagePath, 'NoSuchFunction()'),
        throwsQueryRejected('/abci.StringError'),
      );
    });
  });

  group('fetchRealmFunctions', () {
    test('sends vm/qfuncs with the package path', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        functionsResponse,
      );

      await client.fetchRealmFunctions(usersPackagePath);

      expect(decodeQueryParameters(requestBodies.single), {
        'path': 'vm/qfuncs',
        'data': usersPackagePath,
      });
    });

    test('returns each function with named, typed values', () async {
      final (client, _) = createClientAnsweringWith(functionsResponse);

      final functions = await client.fetchRealmFunctions(usersPackagePath);
      final isCanonicalTaken = functions.firstWhere(
        (function) => function.name == 'IsCanonicalTaken',
      );

      expect(functions, hasLength(21));
      expect(
        isCanonicalTaken.parameters.map((value) => (value.name, value.type)),
        [('name', 'string')],
      );
      expect(
        isCanonicalTaken.results.map((value) => (value.name, value.type)),
        [('existing', 'string'), ('taken', 'bool')],
      );
    });

    test('returns no values where the node writes null', () async {
      final (client, _) = createClientAnsweringWith(functionsResponse);

      final functions = await client.fetchRealmFunctions(usersPackagePath);
      final controllers = functions.firstWhere(
        (function) => function.name == 'Controllers',
      );
      final addControllerAtGenesis = functions.firstWhere(
        (function) => function.name == 'AddControllerAtGenesis',
      );

      expect(controllers.parameters, isEmpty);
      expect(addControllerAtGenesis.results, isEmpty);
    });

    test('leaves out the realm parameter of a crossing function', () async {
      final (client, _) = createClientAnsweringWith(functionsResponse);

      final functions = await client.fetchRealmFunctions(usersPackagePath);
      final registerUser = functions.firstWhere(
        (function) => function.name == 'RegisterUser',
      );
      final addControllerAtGenesis = functions.firstWhere(
        (function) => function.name == 'AddControllerAtGenesis',
      );

      expect(registerUser.isCrossing, isTrue);
      expect(registerUser.parameters.map((value) => value.name), [
        'name',
        'address_XXX',
      ]);
      expect(addControllerAtGenesis.isCrossing, isTrue);
      expect(addControllerAtGenesis.parameters.map((value) => value.name), [
        'addr',
      ]);
    });

    test(
      'reports functions without a realm parameter as not crossing',
      () async {
        final (client, _) = createClientAnsweringWith(functionsResponse);

        final functions = await client.fetchRealmFunctions(usersPackagePath);
        final isNameTaken = functions.firstWhere(
          (function) => function.name == 'IsNameTaken',
        );

        expect(isNameTaken.isCrossing, isFalse);
        expect(isNameTaken.parameters.map((value) => value.name), ['name']);
      },
    );
  });
}
