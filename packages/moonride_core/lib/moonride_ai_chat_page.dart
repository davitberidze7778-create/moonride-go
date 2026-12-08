import 'package:flutter/material.dart';
import 'moonride_ai_service.dart';
import 'moonride_core.dart';

/// Shared in-app ChatGPT assistant page for all MOONRIDE account roles.
class MoonrideAiChatPage extends StatefulWidget {
  const MoonrideAiChatPage({super.key});

  @override
  State<MoonrideAiChatPage> createState() => _MoonrideAiChatPageState();
}

class _MoonrideAiChatPageState extends State<MoonrideAiChatPage> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _service = MoonrideAiService();
  final List<Map<String, String>> _messages = [];
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    _controller.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _sending = true;
    });
    _scrollToBottom();
    try {
      final history = _messages.length > 12
          ? _messages.skip(_messages.length - 12).toList(growable: false)
          : List<Map<String, String>>.from(_messages);
      final answer = await _service.reply(messages: history);
      if (!mounted) return;
      setState(() => _messages.add({'role': 'assistant', 'content': answer}));
    } catch (_) {
      if (!mounted) return;
      setState(() => _messages.add({
        'role': 'assistant',
        'content': 'ასისტენტი დროებით მიუწვდომელია. სცადე მოგვიანებით ან დაუკავშირდი მხარდაჭერას.',
      }));
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.auto_awesome, color: MoonrideColors.blueBright),
          SizedBox(width: 10),
          Text('MOONRIDE AI'),
        ]),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _messages.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.forum_outlined, size: 48, color: MoonrideColors.blueBright),
                            SizedBox(height: 14),
                            Text(
                              'გამარჯობა! მე ვარ MOONRIDE-ის ასისტენტი.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'მკითხე აპლიკაციის, ანგარიშის ან მგზავრობის შესახებ.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: MoonrideColors.muted),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: _messages.length + (_sending ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (_sending && index == _messages.length) {
                          return const Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          );
                        }
                        final message = _messages[index];
                        final isUser = message['role'] == 'user';
                        return Align(
                          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
                            margin: const EdgeInsets.symmetric(vertical: 5),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                            decoration: BoxDecoration(
                              color: isUser ? MoonrideColors.blue : MoonrideColors.panel,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(message['content'] ?? ''),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 4000,
                      enabled: !_sending,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'დაწერე შეტყობინება...',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'გაგზავნა',
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
