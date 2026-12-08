import 'agent_mortgage_transport.dart';

MortgageWire createWire() => _UnavailableWire();

class _UnavailableWire implements MortgageWire {
  @override
  Future<MortgageWireResponse> request(
    String method,
    String path,
    String accept, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    throw const MortgageTransportError('unavailable on this platform');
  }

  @override
  void cancel() {}
  @override
  void dispose() {}
}
