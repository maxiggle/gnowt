import 'package:gno_dart/gno_dart.dart';

final Uri onyxRpcUrl = Uri.parse('https://rpc.onyx.testnets.gno.land:443');
const onyxChainId = 'onyx-1';

// Fixed until gno_dart can simulate gas. The first MsgSend on onyx-1 used
// 1,237,038 gas (Dec 3, 2026), so this leaves about 60% headroom.
const msgSendFee = TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1000000);
