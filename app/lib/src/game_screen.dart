import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:stage_contract/stage_contract.dart';

import 'progress.dart';
import 'scene_view.dart';
import 'sprites.dart';
import 'theme.dart';

/// How the game screen was left.
enum GameExit { back, next }

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.stage,
    required this.progress,
    this.hasNext = false,
    this.initialWorld,
    this.spriteBuilder = placeholderSprite,
  });
  final Stage stage;
  final Progress progress;
  final bool hasNext;
  final SpriteBuilder spriteBuilder;

  /// Lets tests start from any reachable world.
  final World? initialWorld;

  @override
  State<GameScreen> createState() => GameScreenState();
}

class GameScreenState extends State<GameScreen> {
  late World world = widget.initialWorld ?? widget.stage.initialWorld;
  String? _feedback;
  int? _stars;

  Stage get _stage => widget.stage;

  /// The one path for scene touches, screen reader and action list alike.
  void _act(StageAction action) {
    if (!isAvailable(_stage, world, action)) return;
    setState(() {
      world = perform(_stage, world, action);
      _feedback = action.feedback;
      if (isWon(_stage, world)) _stars = widget.progress.solve(_stage.id);
    });
  }

  void _reset() => setState(() {
    world = _stage.initialWorld;
    _feedback = null;
    _stars = null;
  });

  Future<void> _showActions() async {
    final chosen = await showModalBottomSheet<StageAction>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(12),
          children: [
            const Text('کارها', style: TextStyle(fontWeight: FontWeight.w700)),
            for (final a in availableActions(_stage, world))
              ListTile(
                key: ValueKey('action-${a.id}'),
                title: Text(a.label),
                onTap: () => Navigator.pop(context, a),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) _act(chosen);
  }

  Future<void> _showHints() async {
    var level = math.max(1, widget.progress.hintsOf(_stage.id));
    widget.progress.seeHint(_stage.id, level);
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          scrollable: true,
          title: Text('راهنمای ${_digits(level)}'),
          content: Text(_stage.hints[level - 1]),
          actions: [
            if (level < _stage.hints.length)
              TextButton(
                onPressed: () => setDialog(() {
                  level++;
                  widget.progress.seeHint(_stage.id, level);
                }),
                child: const Text('راهنمای بعدی'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('باشه'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          if (w >= _sideWidth && h >= referenceHeightDp) return _wide(w, h);
          if (w >= referenceWidthDp && h >= _scrollHeight) {
            return h >= _fixedHeight ? _tall(w, h) : _scrolling(w, h);
          }
          return _compact(w);
        },
      ),
    ),
  );

  // Every layout with a touchable scene keeps it at least 320 x 400, the size
  // the contract checks 48dp targets at. Where that cannot be done the scene
  // is only a picture and the moves are listed as buttons.

  static const _bar = 56.0;

  /// Room for the header, one card, the reference scene and the bar.
  static const _fixedHeight = referenceHeightDp + 3 * _bar;

  /// Below this a scrolled page could be all scene, with nothing to drag.
  static const _scrollHeight = referenceHeightDp + 64;

  /// Narrowest side column next to a reference scene.
  static const _sideColumn = 200.0;
  static const _sideWidth = referenceWidthDp + _sideColumn;

  Widget _scene(double height) => Center(
    child: SizedBox(
      width: height * referenceWidthDp / referenceHeightDp,
      height: height,
      child: SceneView(
        key: const Key('scene'),
        stage: _stage,
        world: world,
        onAction: _act,
        spriteBuilder: widget.spriteBuilder,
      ),
    ),
  );

  Widget _textArea() => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _cards(),
    ),
  );

  Widget _controls() =>
      SizedBox(height: _bar, child: _stars == null ? _playBar() : _resultBar());

  /// Scene first; text scrolls in what is left.
  Widget _tall(double width, double height) => Column(
    children: [
      SizedBox(height: _bar, child: _header()),
      Expanded(child: _textArea()),
      _scene(math.min(width * 1.25, height - 3 * _bar)),
      _controls(),
    ],
  );

  /// Landscape and large screens: scene beside the text.
  Widget _wide(double width, double height) => Row(
    children: [
      Expanded(
        child: Column(
          children: [
            SizedBox(height: _bar, child: _header()),
            Expanded(child: _textArea()),
            _controls(),
          ],
        ),
      ),
      SizedBox(
        width:
            math.min(height, (width - _sideColumn) * 1.25) *
            referenceWidthDp /
            referenceHeightDp,
        child: _scene(math.min(height, (width - _sideColumn) * 1.25)),
      ),
    ],
  );

  /// Short portrait: the whole page scrolls, except by dragging the scene.
  Widget _scrolling(double width, double height) => SingleChildScrollView(
    key: const Key('page'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: _bar, child: _header()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _cards(),
          ),
        ),
        _scene(math.min(width * 1.25, height - 64)),
        _controls(),
      ],
    ),
  );

  /// Too small for a touchable scene: every move is a full size button.
  Widget _compact(double width) => ListView(
    key: const Key('compact'),
    padding: const EdgeInsets.all(8),
    children: [
      SizedBox(height: _bar, child: _header()),
      ..._cards(),
      Center(
        child: SizedBox(
          width: math.max(0, math.min(width - 16, 192)),
          height: math.max(0, math.min(width - 16, 192)) * 1.25,
          child: SceneView(
            key: const Key('picture'),
            stage: _stage,
            world: world,
            onAction: _act,
            interactive: false,
            spriteBuilder: widget.spriteBuilder,
          ),
        ),
      ),
      if (_stars == null) ...[
        for (final a in availableActions(_stage, world))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              key: ValueKey('action-${a.id}'),
              onPressed: () => _act(a),
              child: Text(a.label, textAlign: TextAlign.center),
            ),
          ),
      ],
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: _stars == null
            ? [_hintButton(), _skipButton()]
            : _resultButtons(),
      ),
    ],
  );

  List<Widget> _cards() => [
    if (_feedback case final text?)
      Semantics(
        liveRegion: true,
        child: _Card(text, key: const Key('feedback')),
      ),
    if (_stars case final stars?) ...[
      _Card('${'★' * stars}${'☆' * (3 - stars)}', key: const Key('stars')),
      _Card(_stage.joke),
      _Card('چرا این بود؟ ${_stage.why}'),
    ] else if (!_stage.objects.values.any((o) => o.role == ObjectRole.prompt))
      _Card(_stage.prompt),
  ];

  Widget _header() => Row(
    children: [
      IconButton(
        tooltip: 'بازگشت',
        onPressed: () => Navigator.pop(context, GameExit.back),
        icon: const Icon(Icons.arrow_back),
      ),
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _stage.title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      IconButton(
        tooltip: 'بازنشانی',
        onPressed: _reset,
        icon: const Icon(Icons.refresh),
      ),
    ],
  );

  Widget _hintButton() =>
      FilledButton(onPressed: _showHints, child: const Text('راهنما'));

  Widget _skipButton() => OutlinedButton(
    onPressed: () {
      widget.progress.skip(_stage.id);
      Navigator.pop(context, GameExit.back);
    },
    child: const Text('رد کردن'),
  );

  Widget _playBar() => _row([
    _hintButton(),
    OutlinedButton(onPressed: _showActions, child: const Text('کارها')),
    _skipButton(),
  ]);

  List<Widget> _resultButtons() => [
    if (widget.hasNext)
      FilledButton(
        onPressed: () => Navigator.pop(context, GameExit.next),
        child: const Text('مرحلهٔ بعد'),
      ),
    OutlinedButton(
      onPressed: () => Navigator.pop(context, GameExit.back),
      child: const Text('مراحل'),
    ),
  ];

  Widget _resultBar() => _row(_resultButtons());

  /// Scrolls sideways at large text sizes; buttons are never scaled down.
  Widget _row(List<Widget> buttons) => Center(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(spacing: 12, children: buttons),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 4),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: card,
      border: const Border.fromBorderSide(inkBorder),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 17),
    ),
  );
}

String _digits(int n) =>
    String.fromCharCodes('$n'.codeUnits.map((c) => c - 0x30 + 0x6F0));
