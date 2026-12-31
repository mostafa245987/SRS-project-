import 'package:flutter/material.dart';

import '../api/drivecare_api.dart';
import '../api/models.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import 'booking_screen.dart';

class _ChatTurn {
  _ChatTurn.user(this.text) : reply = null;

  _ChatTurn.assistant(this.reply) : text = '';

  final String text;
  final ChatReply? reply;

  bool get isUser => reply == null;
}

class _Generation {
  const _Generation(this.session, this.conversation);

  final int session;
  final int conversation;
}

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatTurn> _turns = [];

  bool _busy = false;
  bool _locked = false;
  String? _errorText;
  String _lastText = '';
  int _sessionSeen = 0;
  int _conversation = 0;
  AppState? _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    if (_state != state) {
      _state?.removeListener(_onStateChanged);
      _state = state;
      _sessionSeen = state.sessionGeneration;
      _conversation = state.conversationGeneration;
      state.addListener(_onStateChanged);
    }
  }

  @override
  void dispose() {
    _state?.removeListener(_onStateChanged);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// A new login, logout or Demo switch ends the current chat.
  void _onStateChanged() {
    final state = AppScope.of(context);
    if (state.sessionGeneration != _sessionSeen) {
      _sessionSeen = state.sessionGeneration;
      _conversation = state.conversationGeneration;
      if (mounted) {
        setState(_resetConversation);
      }
      return;
    }
    if (state.conversationGeneration != _conversation) {
      _conversation = state.conversationGeneration;
      if (mounted) {
        setState(_resetConversation);
      }
    }
  }

  void _resetConversation() {
    _turns.clear();
    _input.clear();
    _busy = false;
    _locked = false;
    _errorText = null;
    _lastText = '';
  }

  _Generation get _generation {
    final state = AppScope.of(context);
    return _Generation(state.sessionGeneration, _conversation);
  }

  bool _isCurrent(_Generation request) {
    if (!mounted) return false;
    final state = AppScope.of(context);
    return state.sessionGeneration == request.session &&
        _conversation == request.conversation &&
        state.isSessionActive(request.session);
  }

  void _newChat() {
    final state = AppScope.of(context);
    if (state.loading) return;
    final generation = state.startNewChat();
    if (!mounted) return;
    setState(() {
      _conversation = generation;
      _resetConversation();
    });
  }

  void _selectVehicle(Vehicle value) {
    final state = AppScope.of(context);
    state.selectVehicle(value);
    if (!mounted) return;
    setState(() {
      _conversation = state.conversationGeneration;
      _resetConversation();
    });
  }

  void _lockConversation() {
    setState(() {
      _locked = true;
      _busy = false;
      _errorText = null;
      _input.clear();
    });
  }

  Future<void> _send() async {
    if (_busy || _locked) return;
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (text.length > 1000) {
      setState(() => _errorText = tr(context, 'chatTooLong'));
      return;
    }
    final state = AppScope.of(context);
    final request = _generation;
    final history = <Map<String, String>>[
      for (final turn in _turns)
        if (turn.isUser)
          {'role': 'user', 'content': turn.text}
        else if (turn.reply != null && turn.reply!.reply.isNotEmpty)
          {'role': 'assistant', 'content': turn.reply!.reply},
    ];

    _input.clear();
    setState(() {
      _busy = true;
      _errorText = null;
      _lastText = text;
    });
    _scrollToEnd();

    try {
      final reply = await state.askAutoCare(message: text, history: history);
      if (!_isCurrent(request)) return;
      if (reply.urgent) {
        _lockConversation();
        return;
      }
      setState(() {
        _turns.add(_ChatTurn.user(text));
        _turns.add(_ChatTurn.assistant(reply));
        while (_turns.length > 20) {
          _turns.removeAt(0);
        }
      });
    } on ApiException catch (error) {
      if (!_isCurrent(request)) return;
      setState(() {
        _errorText = (error.statusCode == 429)
            ? tr(context, 'chatRateLimited')
            : tr(context, 'chatUnavailable');
      });
    } catch (_) {
      if (!_isCurrent(request)) return;
      setState(() => _errorText = tr(context, 'chatUnavailable'));
    } finally {
      if (_isCurrent(request)) {
        setState(() => _busy = false);
        if (!_locked) _scrollToEnd();
      }
    }
  }

  void _retryLast() {
    if (_busy || _locked || _lastText.isEmpty) return;
    _input.text = _lastText;
    _send();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 120,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _openBooking(String summary) {
    final state = AppScope.of(context);
    if (_locked) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookingScreen(
          initialDescription: summary,
          initialVehicleId: state.vehicle?.vehicleId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final vehicles = state.vehicles;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: PageHeader(
                      title: tr(context, 'assistant'),
                      subtitle: tr(context, 'assistantSubtitle'),
                      actions: [
                        StatusBadge(
                          label: tr(
                            context,
                            state.isLive ? 'liveBadge' : 'demoBadge',
                          ),
                          tone: state.isLive
                              ? BadgeTone.positive
                              : BadgeTone.warning,
                          dot: true,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('ask_reset'),
                    tooltip: tr(context, 'newChat'),
                    onPressed: state.loading ? null : _newChat,
                    icon: Icon(Icons.add_comment_outlined, size: 20, color: c.gold),
                  ),
                ],
              ),
            ),
            if (state.isDemo)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(
                  tr(context, 'demoNoNetwork'),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: c.warning,
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                children: [
                  if (_locked) _urgentBanner(context),
                  if (!_locked && _turns.isEmpty) _disclosure(context),
                  if (!_locked && vehicles.length > 1) ...[
                    const SizedBox(height: 12),
                    _vehiclePicker(context, vehicles, state.vehicle),
                  ],
                  for (final turn in _turns) ...[
                    const SizedBox(height: 12),
                    if (turn.isUser)
                      _UserBubble(text: turn.text)
                    else
                      _ReplyBubble(
                        reply: turn.reply!,
                        onBook:
                            turn == _turns.last &&
                                !_locked &&
                                !_busy &&
                                turn.reply!.suggestedBookingSummary != null &&
                                state.vehicle != null
                            ? () => _openBooking(
                                turn.reply!.suggestedBookingSummary!,
                              )
                            : null,
                        onQuestion: _locked || _busy
                            ? null
                            : (question) {
                                _input.text = question;
                                _input.selection = TextSelection.collapsed(
                                  offset: question.length,
                                );
                              },
                      ),
                  ],
                  if (_busy)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        tr(context, 'scanning'),
                        style: context.text.bodySmall,
                      ),
                    ),
                  if (_errorText != null && !_locked)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: AppCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(
                              Icons.cloud_off_rounded,
                              size: 17,
                              color: c.warning,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorText!,
                                key: const Key('ask_error'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.45,
                                  fontWeight: FontWeight.w500,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                            TextButton(
                              key: const Key('ask_retry'),
                              onPressed: _busy ? null : _retryLast,
                              child: Text(
                                tr(context, 'retry'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: c.gold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Column(
                children: [
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('ask_input'),
                            controller: _input,
                            enabled: !_locked && !_busy && !state.loading,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 1000,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: tr(
                                context,
                                _locked
                                    ? 'chatEnded'
                                    : 'assistantPlaceholder',
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: IconButton.filled(
                            key: const Key('ask_send'),
                            onPressed: _locked || _busy ? null : _send,
                            tooltip: tr(context, 'send'),
                            style: IconButton.styleFrom(
                              backgroundColor: c.gold,
                              foregroundColor: c.onGold,
                            ),
                            icon: Icon(
                              Directionality.of(context) == TextDirection.rtl
                                  ? Icons.arrow_back_rounded
                                  : Icons.arrow_forward_rounded,
                              size: 19,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(context, 'assistantDisclaimer'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: c.textSecondary.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _urgentBanner(BuildContext context) {
    final c = context.colors;
    return Container(
      key: const Key('ask_warning'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.danger,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, size: 30, color: Colors.white),
          const SizedBox(height: 6),
          Text(
            tr(context, 'urgentSafetyTitle'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(context, 'urgentSafetyBody'),
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.5,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr(context, 'assistantLockedNote'),
            style: TextStyle(
              fontSize: 10,
              height: 1.4,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: _newChat,
            child: Text(
              tr(context, 'newChat'),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _disclosure(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon: Icons.auto_awesome_rounded, size: 36),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  tr(context, 'assistantGreeting'),
                  style: context.text.bodyLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tr(context, 'aiDisclosure'),
            key: const Key('ask_disclosure'),
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _vehiclePicker(BuildContext context, List<Vehicle> vehicles, Vehicle? selected) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in vehicles)
          _VehicleChip(
            key: Key('ask_vehicle_${option.vehicleId}'),
            label: '${option.make} ${option.model}',
            plate: option.plateNumber,
            selected: selected?.vehicleId == option.vehicleId,
            onTap: () => _selectVehicle(option),
          ),
      ],
    );
  }
}

class _VehicleChip extends StatelessWidget {
  const _VehicleChip({
    super.key,
    required this.label,
    required this.plate,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String plate;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.gold.withValues(alpha: 0.10) : c.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? c.gold.withValues(alpha: 0.55) : c.border,
          ),
        ),
        child: Text(
          '$label · $plate',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? c.gold : c.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: c.gold.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.gold.withValues(alpha: 0.35)),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.45,
            fontWeight: FontWeight.w600,
            color: c.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _ReplyBubble extends StatelessWidget {
  const _ReplyBubble({
    required this.reply,
    this.onBook,
    this.onQuestion,
  });

  final ChatReply reply;
  final VoidCallback? onBook;
  final ValueChanged<String>? onQuestion;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 15, color: c.gold),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr(context, 'assistant'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.gold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            reply.reply,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              fontWeight: FontWeight.w500,
              color: c.textPrimary,
            ),
          ),
          if (reply.possibleCauses.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              tr(context, 'possibleCauses'),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            for (final cause in reply.possibleCauses)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• $cause',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
              ),
          ],
          if (reply.followUpQuestions.isNotEmpty && onQuestion != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final question in reply.followUpQuestions)
                  InkWell(
                    onTap: () => onQuestion!(question),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border),
                      ),
                      child: Text(
                        question,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (onBook != null) ...[
            const SizedBox(height: 12),
            GoldButton(
              key: const Key('ask_book'),
              label: tr(context, 'bookInspection'),
              icon: Icons.event_available_rounded,
              height: 42,
              onTap: onBook,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            tr(context, 'assistantDisclaimer'),
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
