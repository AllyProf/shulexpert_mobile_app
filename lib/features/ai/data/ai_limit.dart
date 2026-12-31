import '../../../core/api/api_exception.dart';

enum AiLimitKind {
  /// The shared AI credits are used up.
  credits,

  /// This user sent too many messages in a short time.
  minute,

  /// This user sent all their messages for today.
  daily,
}

/// The AI cannot be used until [until].
class AiLimit {
  final DateTime until;
  final AiLimitKind kind;

  const AiLimit(this.until, this.kind);

  Duration get left {
    final d = until.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  bool get isOver => left == Duration.zero;

  static AiLimit _after(int seconds, String? code) =>
      AiLimit(DateTime.now().add(Duration(seconds: seconds)), switch (code) {
        'ai_user_limit' => AiLimitKind.minute,
        'ai_daily_limit' => AiLimitKind.daily,
        _ => AiLimitKind.credits,
      });

  /// Reads `limit` from the bootstrap reply. Older servers do not send it.
  static AiLimit? fromBootstrap(Object? raw) {
    if (raw is! Map) return null;
    final seconds = int.tryParse('${raw['retry_after']}') ?? 0;
    return seconds > 0 ? _after(seconds, '${raw['code']}') : null;
  }

  static AiLimit? fromError(ApiException e) {
    if (e.statusCode != 429) return null;
    if (e.retryAfter != null) return _after(e.retryAfter!, e.code);
    // Older servers only mention the seconds in the text.
    final seconds = RegExp(r'\d+').firstMatch(e.message)?.group(0);
    return _after(int.tryParse(seconds ?? '') ?? 60, 'ai_user_limit');
  }
}
