# voice_phonemes
mic -> VAD -> wav2vec2 phonemes (ONNX) -> accent-weighted dictionary match -> words

## Setup
1. `flutter create . --project-name voice_phonemes` (adds android/ios/desktop folders; keeps lib/ and pubspec.yaml)
2. Model: `python tools/export_model.py` (writes assets/model/model.int8.onnx + vocab.json)
3. Word lists (download, then build each language):
   - en: your websters_dict.json
   - fr: https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/fr/fr_50k.txt
   - yo: https://kaikki.org/dictionary/Yoruba/kaikki.org-dictionary-Yoruba.jsonl  (verify link on kaikki.org)
   ```
   python tools/build_language.py en en-us websters_dict.json
   python tools/build_language.py fr fr-fr fr_50k.txt
   python tools/build_language.py yo yo kaikki.org-dictionary-Yoruba.jsonl
   ```
4. `flutter pub get && flutter run`

## Permissions
- Android: `<uses-permission android:name="android.permission.RECORD_AUDIO"/>`, minSdk 24
- iOS: NSMicrophoneUsageDescription in Info.plist
- macOS: com.apple.security.device.audio-input in both entitlements files
