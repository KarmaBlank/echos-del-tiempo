import '../../../netcode/p2p_webrtc/signaling_service.dart';
import '../../../netcode/p2p_webrtc/webrtc_net_session.dart';
import 'survivor_session.dart';

/// P2P rooms for Vigilia (§ 8.1): the very same WebRTC data channels and
/// Firestore signaling (`rooms/{code}`) as the RPG. Only the room's
/// transport is reused ([WebRTCNetSession.openRoom] / `joinRoom`); the
/// game messages on top are Vigilia's own (`hello` with `g: vigil`), so
/// a room of another game rejects us and we reject its players.
class WebRtcSurvivorTransport implements SurvivorTransport {
  WebRtcSurvivorTransport(SignalingService signaling)
      : _rtc = WebRTCNetSession(signaling: signaling, lossyLane: true);

  final WebRTCNetSession _rtc;

  @override
  Future<String> open(void Function(PeerLink link) onPeer) =>
      _rtc.openRoom(onPeer);

  @override
  Future<PeerLink> join(String code) => _rtc.joinRoom(code);

  @override
  Future<void> close() => _rtc.closeTransport();
}
