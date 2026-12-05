// Raw JSON-RPC responses from onyx-1 (rpc.onyx.testnets.gno.land), captured
// with curl on Dec 5, 2026, for the queries gno_dart sends about GRC20 tokens
// in the gno.land/r/nt/grc20reg/v0 registry. escapedStringResponse answers
// a vm/qeval of a string literal holding quotes, a backslash, a tab, an
// unprintable rune, raw bytes and an emoji, to show how the node quotes
// strings.
//
// The factory token is GBLD of gno.land/r/demo/defi/grc20factory.

const factoryTokenNameResponse = '''
{"jsonrpc":"2.0","id":1,"result":{"response":{"ResponseBase":{"Error":null,"Data":"KCJHbm9CdWlsZGVyIENvaW4iIHN0cmluZyk=","Events":null,"Log":"","Info":""},"Key":null,"Value":null,"Proof":null,"Height":"0"}}}
''';

const factoryTokenSymbolResponse = '''
{"jsonrpc":"2.0","id":1,"result":{"response":{"ResponseBase":{"Error":null,"Data":"KCJHQkxEIiBzdHJpbmcp","Events":null,"Log":"","Info":""},"Key":null,"Value":null,"Proof":null,"Height":"0"}}}
''';

const factoryTokenDecimalsResponse = '''
{"jsonrpc":"2.0","id":1,"result":{"response":{"ResponseBase":{"Error":null,"Data":"KDYgaW50KQ==","Events":null,"Log":"","Info":""},"Key":null,"Value":null,"Proof":null,"Height":"0"}}}
''';

const factoryTokenBalanceResponse = '''
{"jsonrpc":"2.0","id":1,"result":{"response":{"ResponseBase":{"Error":null,"Data":"KDEwMDAwMDAgaW50NjQp","Events":null,"Log":"","Info":""},"Key":null,"Value":null,"Proof":null,"Height":"0"}}}
''';

const unknownTokenResponse = r'''
{"jsonrpc":"2.0","id":1,"result":{"response":{"ResponseBase":{"Error":{"@type":"/abci.StringError","value":"unknown token: gno.land/r/demo/defi/grc20factory.NOPE"},"Data":null,"Events":null,"Log":"--= Error =--\nData: errors.FmtError{format:\"unknown token: gno.land/r/demo/defi/grc20factory.NOPE\", args:[]interface {}(nil)}\nMsg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - VM panic: unknown token: gno.land/r/demo/defi/grc20factory.NOPE\nStacktrace:\npanic: unknown token: gno.land/r/demo/defi/grc20factory.NOPE\nMustGet at gno.land/r/nt/grc20reg/v0/grc20reg.gno:71\n\n\nStack Trace:\n    0  /gnoroot/tm2/pkg/errors/errors.go:88\n    1  /gnoroot/tm2/pkg/errors/errors.go:103\n    2  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1567\n    3  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1527\n    4  /usr/local/go/src/runtime/panic.go:783\n    5  /gnoroot/gnovm/pkg/gnolang/machine.go:1891\n... 28 more lines elided","Info":""},"Key":null,"Value":null,"Proof":null,"Height":"0"}}}
''';

const escapedStringResponse = '''
{"jsonrpc":"2.0","id":1,"result":{"response":{"ResponseBase":{"Error":null,"Data":"KCJxXCJiXFxzIMOpXHUwMGFkXHgwMVx4ZmZcdPCfmIAiIHN0cmluZyk=","Events":null,"Log":"","Info":""},"Key":null,"Value":null,"Proof":null,"Height":"0"}}}
''';
