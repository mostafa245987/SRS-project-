import 'models.dart';

/// Offline Ask AutoCare fixtures. They mirror the safety patterns in
/// SERVER/src/services/symptomChat.js and never touch the network.
final RegExp _urgent = RegExp(
  r"""smok(?:e|ing)|"""
  r"""brakes? went out|brakes? are out|brakes? quit|brake fluid leak|won't brake|brakes? (?:are )?(?:not responding|unresponsive)|"""
  r"""burn(?:t|ing).{0,20}(?:smell|odou?r)|smell.{0,25}burn|on fire|"""
  r"""overheat|"""
  r"""(?:temperature|temp).{0,20}(?:red|high|warning)|"""
  r"""steam|"""
  r"""oil.{0,15}(?:pressure|light|warning|lamp)|"""
  r"""(?:petrol|fuel|gasoline|gas).{0,20}(?:leak|smell|drip)|"""
  r"""(?:lost|loss|unable|can't|cannot|no ).{0,15}steer|"""
  r"""(?:brak|pedal).{0,35}(?:fail|spong|soft|floor|gone|lost|loss|not work)|"""
  r"""(?:cannot|can't|won't|doesn't|not|unable to) stop|"""
  r"""فقدان السيطره|دخان|حريق|بخار|سخون|بتسخن|"""
  r"""حرار.{0,18}(?:عال|حمرا|مرتفع|المحرك)|"""
  r"""(?:فرامل|مكابح|دواسه).{0,35}(?:ساب|فشل|مفيش|مش|لا تعمل|توقفت|تهبط|عطل)""",
  caseSensitive: false,
);

bool urgentSymptoms(Iterable<String> messages) {
  final text = messages
      .join(' ')
      .replaceAll(RegExp(r'[\u064B-\u065F\u0640\u200B-\u200F]'), '')
      .replaceAll(RegExp('[إأآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'\s+'), ' ');
  return _urgent.hasMatch(text);
}

ChatReply demoChatReply({
  required String message,
  required List<Map<String, String>> history,
  required bool arabic,
}) {
  final all = [
    ...history.where((turn) => turn['role'] == 'user').map((t) => t['content'] ?? ''),
    message,
  ];
  if (urgentSymptoms(all)) {
    return ChatReply(
      reply: arabic
          ? 'توقف في مكان آمن فور إمكان ذلك. لا تواصل القيادة واطلب مساعدة فورية.'
          : 'Stop as soon as it is safe. Do not continue driving. Seek immediate assistance.',
      urgent: true,
      safetyNotice: arabic
          ? 'توقف في مكان آمن فور إمكان ذلك. لا تواصل القيادة واطلب مساعدة فورية.'
          : 'Stop as soon as it is safe. Do not continue driving. Seek immediate assistance.',
      possibleCauses: const [],
      followUpQuestions: const [],
    );
  }

  final text = all.join(' ').toLowerCase();
  final brake = text.contains('brak') || text.contains('فرامل');
  final vibration = text.contains('vibr') || text.contains('اهتزاز');
  final cause = brake
      ? (arabic ? 'تآكل تيل الفرامل' : 'Brake pad wear')
      : vibration
      ? (arabic ? 'عدم اتزان العجلات' : 'Wheel imbalance')
      : (arabic ? 'خلل متقطع يحتاج إلى فحص' : 'An intermittent fault that needs inspection');
  return ChatReply(
    reply: arabic
        ? 'ساعدنا في تحديد وقت ظهور المشكلة.'
        : 'Let us narrow down when this happens.',
    urgent: false,
    possibleCauses: [cause],
    followUpQuestions: arabic
        ? ['هل تظهر أثناء الحركة؟', 'هل يحدث ذلك أحيانا فقط؟']
        : ['Does it happen while moving?', 'Only sometimes?'],
    suggestedBookingSummary: brake
        ? (arabic ? 'صوت عند استخدام الفرامل' : 'Noise during braking')
        : vibration
        ? (arabic ? 'اهتزاز السيارة' : 'Vehicle vibration')
        : (arabic ? 'فحص مشكلة أبلغ عنها السائق' : 'Inspect driver-reported concern'),
  );
}
