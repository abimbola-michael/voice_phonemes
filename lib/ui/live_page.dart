import 'package:flutter/material.dart';
import '../core/session.dart';
import 'waveform.dart';

class LivePage extends StatelessWidget {
  final LiveSession session;
  const LivePage(this.session, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Waveform(session.wave),
            const SizedBox(height: 12),
            const Text('Phonemes', style: TextStyle(color: Colors.white54)),
            Text(session.phonemes.isEmpty ? '…' : session.phonemes,
                style: const TextStyle(fontSize: 20, fontFamily: 'monospace', color: Colors.amberAccent)),
            const SizedBox(height: 16),
            const Text('Words', style: TextStyle(color: Colors.white54)),
            Expanded(
              child: SingleChildScrollView(
                reverse: true,
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: session.committed.join(' ')),
                  if (session.live.isNotEmpty)
                    TextSpan(
                        text: ' ${session.live.join(' ')}',
                        style: const TextStyle(color: Colors.cyanAccent)),
                ]), style: const TextStyle(fontSize: 30, height: 1.4)),
              ),
            ),
            if (session.error.isNotEmpty) Text(session.error, style: const TextStyle(color: Colors.redAccent)),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: session.running ? session.stop : session.start,
                  icon: Icon(session.running ? Icons.stop : Icons.mic),
                  label: Text(session.running ? 'Stop' : 'Start listening'),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(onPressed: session.clear, child: const Text('Clear')),
            ]),
          ]),
        ),
      );
}
