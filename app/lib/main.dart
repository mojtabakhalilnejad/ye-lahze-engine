import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'src/home_screen.dart';
import 'src/pack.dart';
import 'src/progress.dart';
import 'src/sprites.dart';
import 'src/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Vazirmatn',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  runApp(
    YeLahzeApp(
      pack: await loadDemoPack(rootBundle),
      progress: await loadProgress(),
    ),
  );
}

class YeLahzeApp extends StatefulWidget {
  const YeLahzeApp({
    super.key,
    required this.pack,
    this.chapterNames = demoChapterNames,
    this.spriteBuilder = placeholderSprite,
    this.progress,
  });
  final Pack pack;

  /// From [loadProgress]. Without it nothing is saved.
  final Progress? progress;

  /// Chapter id to display name.
  final Map<String, String> chapterNames;

  /// Replaces the placeholder drawings, for a pack with its own art.
  final SpriteBuilder spriteBuilder;

  @override
  State<YeLahzeApp> createState() => _YeLahzeAppState();
}

class _YeLahzeAppState extends State<YeLahzeApp> {
  late final _progress = widget.progress ?? Progress();

  @override
  void dispose() {
    if (widget.progress == null) _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'یه لحظه!',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: HomeScreen(
      pack: widget.pack,
      progress: _progress,
      chapterNames: widget.chapterNames,
      spriteBuilder: widget.spriteBuilder,
    ),
  );
}
