import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../core/theme/app_colors.dart';
import 'trip_controller.dart';
import 'trip_service.dart';

/// Quick replies so the passenger can answer without typing (RF-P13).
const passengerQuickReplies = [
  'Ya salgo',
  'Espérame 2 minutos',
  'Estoy en la puerta',
];

/// Quick replies for the driver (RF-C17).
const driverQuickReplies = [
  'En camino',
  'Estoy cerca',
  'Ya llegué',
  'Estoy afuera',
];

/// What a chat sheet shows: the messages, whether it still accepts new
/// ones, and the other person's name.
typedef ChatView = ({List<ChatMessage> messages, bool open, String peer});

Future<void> showTripChat(BuildContext context, WidgetRef ref) {
  final controller = ref.read(tripProvider.notifier);
  return showChatSheet(
    context,
    source: tripProvider.select(
      (s) => (
        messages: s.messages,
        open: s.isLive,
        peer: s.trip?.offer.driver.firstName ?? 'tu conductor',
      ),
    ),
    me: ChatAuthor.passenger,
    quickReplies: passengerQuickReplies,
    onSend: controller.sendMessage,
    onRead: controller.markChatRead,
  );
}

/// The trip chat as a bottom sheet (RN-39), for either side of the ride.
Future<void> showChatSheet(
  BuildContext context, {
  required ProviderListenable<ChatView> source,
  required ChatAuthor me,
  required List<String> quickReplies,
  required ValueChanged<String> onSend,
  required VoidCallback onRead,
}) async {
  onRead();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    // White, so the other person's grey bubbles stand out.
    backgroundColor: AppColors.surface,
    builder: (_) => _TripChat(
      source: source,
      me: me,
      quickReplies: quickReplies,
      onSend: onSend,
    ),
  );
  onRead();
}

class _TripChat extends ConsumerStatefulWidget {
  const _TripChat({
    required this.source,
    required this.me,
    required this.quickReplies,
    required this.onSend,
  });

  final ProviderListenable<ChatView> source;
  final ChatAuthor me;
  final List<String> quickReplies;
  final ValueChanged<String> onSend;

  @override
  ConsumerState<_TripChat> createState() => _TripChatState();
}

class _TripChatState extends ConsumerState<_TripChat> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send(String text) {
    widget.onSend(text);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(widget.source);
    final text = Theme.of(context).textTheme;
    final name = chat.peer;
    final open = chat.open;
    final messages = chat.messages.reversed.toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        // Keeps the text field above the gesture bar.
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Text('Chat con $name', style: text.titleLarge),
                    const Spacer(),
                    Text(
                      open ? 'Se cierra al terminar' : 'Chat cerrado',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              const Divider(height: 20),
              Expanded(
                child: ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: messages.length,
                  itemBuilder: (_, i) => _Bubble(messages[i], me: widget.me),
                ),
              ),
              if (open) ...[
                SizedBox(
                  height: 56,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    children: [
                      for (final reply in widget.quickReplies)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            label: Text(reply),
                            onPressed: () => _send(reply),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _input,
                          maxLength: 200,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.send,
                          onSubmitted: _send,
                          decoration: const InputDecoration(
                            hintText: 'Escribe un mensaje',
                            counterText: '',
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Enviar',
                        iconSize: 28,
                        color: AppColors.action,
                        onPressed: () => _send(_input.text),
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message, {required this.me});

  final ChatMessage message;
  final ChatAuthor me;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (message.author == ChatAuthor.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          message.text,
          textAlign: TextAlign.center,
          style: text.bodySmall,
        ),
      );
    }
    final mine = message.author == me;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.75,
        ),
        decoration: BoxDecoration(
          color: mine ? AppColors.actionSoft : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message.text, style: text.bodyMedium),
            if (message.automatic) Text('automático', style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}
