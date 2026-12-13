typedef ProtocolJson = Map<String, dynamic>;

String protocolRuleAction(String kind, String action) =>
    kind == 'main' &&
        const [
          'pause',
          'finish',
          'completion',
          'focusInterruption',
        ].contains(action)
    ? 'focusInterruption'
    : action;

class CtdpState {
  final bool enabled;
  final bool testMode;
  final bool reservationEnabled;
  final String focusMode;
  final int focusMinutes, reservationMinutes, mainCount, auxCount;
  final int mainBest, auxBest, revision;
  final String mainId, auxId;
  final ProtocolJson? reservation, pending;
  final List<ProtocolJson> precedents, history, nodes, events;
  const CtdpState({
    this.enabled = false,
    this.testMode = false,
    this.reservationEnabled = true,
    this.focusMode = 'down',
    this.focusMinutes = 45,
    this.reservationMinutes = 15,
    this.mainCount = 0,
    this.auxCount = 0,
    this.mainBest = 0,
    this.auxBest = 0,
    this.revision = 0,
    this.mainId = '',
    this.auxId = '',
    this.reservation,
    this.pending,
    this.precedents = const [],
    this.history = const [],
    this.nodes = const [],
    this.events = const [],
  });
  factory CtdpState.fromJson(dynamic value) {
    if (value is! Map) return const CtdpState();
    final j = Map<String, dynamic>.from(value);
    int number(dynamic v, [int fallback = 0]) =>
        (v as num?)?.toInt() ?? fallback;
    ProtocolJson? object(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : null;
    List<ProtocolJson> list(dynamic v) => v is List
        ? v
              .map((item) => Map<String, dynamic>.from(item as Map))
              .toList(growable: false)
        : const [];
    final main = object(j['main']) ?? {}, aux = object(j['aux']) ?? {};
    return CtdpState(
      enabled: j['enabled'] == true,
      testMode: j['testMode'] == true,
      reservationEnabled: j['reservationEnabled'] != false,
      focusMode: j['focusMode'] == 'up' ? 'up' : 'down',
      focusMinutes: number(j['focusMinutes'], 45),
      reservationMinutes: number(j['reservationMinutes'], 15),
      mainCount: number(main['count']),
      auxCount: number(aux['count']),
      mainBest: number(j['mainBest']),
      auxBest: number(j['auxBest']),
      revision: number(j['revision']),
      mainId: main['id'] as String? ?? '',
      auxId: aux['id'] as String? ?? '',
      reservation: object(j['reservation']),
      pending: object(j['pending']),
      precedents: list(j['precedents']),
      history: list(j['history']),
      nodes: list(j['nodes']),
      events: list(j['events']),
    );
  }
  bool get hasObligation => reservation != null || pending != null;
  List<ProtocolJson> rules(String kind, [String? action]) => precedents
      .where(
        (rule) =>
            rule['chainId'] == (kind == 'main' ? mainId : auxId) &&
            (action == null ||
                protocolRuleAction(kind, rule['action'] as String) ==
                    protocolRuleAction(kind, action)),
      )
      .toList(growable: false);
}

String protocolOutcomeLabel(ProtocolJson meta) => switch (meta['outcome']) {
  'success' => '专注链 #${meta['node']}',
  'pending' => '待确认',
  'broken' => '已断链 · 时长保留',
  'exception' => '判例保链 · 未增节点',
  _ => 'CTDP 专注',
};
