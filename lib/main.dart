import 'package:flutter/material.dart';
import 'core/matcher.dart';
import 'core/phoneme_model.dart';
import 'core/session.dart';
import 'ui/live_page.dart';
import 'ui/train_page.dart';

void main() => runApp(MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      debugShowCheckedModeBanner: false,
      home: const Home(),
    ));

const languages = {'en': 'English', 'yo': 'Yorùbá', 'fr': 'Français'};

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  PhonemeModel? model;
  Matcher? matcher;
  LiveSession? session;
  String lang = 'en';
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      model = await PhonemeModel.load();
      session = LiveSession(model!);
      await _setLang(lang);
    } catch (e) {
      error = '$e\n\nDid you copy model.int8.onnx, vocab.json and the lexicons into assets/? See README.';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _setLang(String l) async {
    setState(() => loading = true);
    await session?.stop();
    try {
      matcher = await Matcher.load(l, model!.index, model!.vocabSize);
      session!.setMatcher(matcher!);
      lang = l;
      error = null;
    } catch (e) {
      error = 'Language "$l" not ready: $e';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Voice → Phonemes → Words'),
          actions: [
            DropdownButton<String>(
              value: lang,
              underline: const SizedBox(),
              items: [for (final e in languages.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: model == null ? null : (v) => _setLang(v!),
            ),
            const SizedBox(width: 12),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Live'), Tab(text: 'Train')]),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? Padding(padding: const EdgeInsets.all(20), child: Text(error!))
                : TabBarView(physics: const NeverScrollableScrollPhysics(), children: [
                    LivePage(session!),
                    TrainPage(model: model!, matcher: matcher!, lang: lang),
                  ]),
      ),
    );
  }
}
