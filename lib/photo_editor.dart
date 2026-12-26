import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';

// Редактор фотографий Volna: поворот, зеркало, яркость/контраст/насыщенность,
// рисование, текст и эмодзи-стикеры. Внизу — подпись и кнопка-самолётик
// «отправить»: возвращается Map {path, caption}. ОТМЕНА закрывает без отправки.
class PhotoEditorScreen extends StatefulWidget {
  final String imagePath;
  const PhotoEditorScreen({super.key, required this.imagePath});

  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  final GlobalKey _boundKey = GlobalKey();
  final TextEditingController _captionCtrl = TextEditingController();
  int _imgW = 0;
  int _imgH = 0;
  int _rot = 0; // количество поворотов по 90°
  bool _flip = false;
  double _brightness = 0; // -0.5..0.5
  double _contrast = 0; // -1..1 (0 = нет)
  double _saturation = 0; // -1..1 (0 = нет)
  int _tool =
      0; // 0 нет, 1 рисование, 2 текст, 3 стикеры, 4 коррекция, 5 кроп, 6 размытие
  Color _brushColor = const Color(0xFF00F5D4);
  double _brushWidth = 6;
  final List<Map<String, dynamic>> _strokes = []; // {points, color, width}
  List<Offset> _currentStroke = [];
  final List<Map<String, dynamic>> _blurStrokes = []; // {points, width}
  List<Offset> _currentBlur = [];
  ui.Image? _tiny; // мелкая копия для «пиксельного» размытия
  String _sourcePath = '';
  bool _cropActive = false;
  Rect? _cropRect; // нормализованный (0..1) прямоугольник обрезки
  double _boxW = 0;
  double _boxH = 0;
  double _lastS = 1;
  final List<Map<String, dynamic>> _items =
      []; // {kind: 'emoji'|'text', data, dx, dy, scale}

  @override
  void initState() {
    super.initState();
    _sourcePath = widget.imagePath;
    _decodeSize();
  }

  @override
  void dispose() {
    _captionCtrl.dispose();
    _tiny?.dispose();
    super.dispose();
  }

  Future<void> _decodeSize() async {
    try {
      final bytes = await File(_sourcePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() {
          _imgW = frame.image.width;
          _imgH = frame.image.height;
        });
      }
      frame.image.dispose();
      try {
        final sc = await ui.instantiateImageCodec(bytes, targetWidth: 128);
        final sf = await sc.getNextFrame();
        _tiny = sf.image;
      } catch (_) {}
    } catch (_) {}
  }

  // ===== цветокоррекция =====
  List<double> _identity() =>
      const [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];

  List<double> _saturationMatrix(double s) {
    final r = 0.213 * (1 - s);
    final g = 0.715 * (1 - s);
    final b = 0.072 * (1 - s);
    return [
      r + s,
      g,
      b,
      0,
      0,
      r,
      g + s,
      b,
      0,
      0,
      r,
      g,
      b + s,
      0,
      0,
      0,
      0,
      0,
      1,
      0
    ];
  }

  List<double> _diag(double c, double offset) => [
        c,
        0,
        0,
        0,
        offset,
        0,
        c,
        0,
        0,
        offset,
        0,
        0,
        c,
        0,
        offset,
        0,
        0,
        0,
        1,
        0
      ];

  List<double> _offset(double v) =>
      [1, 0, 0, 0, v, 0, 1, 0, 0, v, 0, 0, 1, 0, v, 0, 0, 0, 1, 0];

  List<double> _mul(List<double> a, List<double> b) {
    final out = List<double>.filled(20, 0);
    for (int r = 0; r < 4; r++) {
      for (int c = 0; c < 5; c++) {
        double sum = 0;
        for (int k = 0; k < 5; k++) {
          final av = a[r * 5 + k];
          final bv = k == 4 ? 1.0 : b[k * 5 + c];
          sum += av * bv;
        }
        out[r * 5 + c] = sum;
      }
    }
    return out;
  }

  List<double> _matrix() {
    List<double> m = _identity();
    if (_saturation != 0) m = _mul(_saturationMatrix(1 + _saturation), m);
    if (_contrast != 0) {
      final c = 1 + _contrast;
      m = _mul(_diag(c, 128 * (1 - c)), m);
    }
    if (_brightness != 0) m = _mul(_offset(255 * _brightness), m);
    return m;
  }

  // ===== рисование и размытие =====
  void _onPanStart(DragStartDetails d) {
    if (_cropActive) return;
    if (_tool == 1) _currentStroke = [d.localPosition];
    if (_tool == 6) _currentBlur = [d.localPosition];
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (_cropActive) return;
    if (_tool == 1 && _currentStroke.isNotEmpty) {
      setState(() => _currentStroke.add(d.localPosition));
    } else if (_tool == 6 && _currentBlur.isNotEmpty) {
      setState(() => _currentBlur.add(d.localPosition));
    }
  }

  void _onPanEnd(DragEndDetails d) {
    if (_cropActive) return;
    if (_tool == 1 && _currentStroke.isNotEmpty) {
      setState(() {
        _strokes.add({
          'points': List<Offset>.from(_currentStroke),
          'color': _brushColor,
          'width': _brushWidth
        });
        _currentStroke = [];
      });
    } else if (_tool == 6 && _currentBlur.isNotEmpty) {
      setState(() {
        _blurStrokes.add(
            {'points': List<Offset>.from(_currentBlur), 'width': _brushWidth});
        _currentBlur = [];
      });
    }
  }

  // ===== обрезка: отображаемая область -> исходные пиксели =====
  Rect _displayRectToImage(Rect r) {
    Offset mapToImage(Offset p) {
      double dx = p.dx - _boxW / 2;
      double dy = p.dy - _boxH / 2;
      final int k = ((_rot % 4) + 4) % 4;
      double rx, ry;
      switch (k) {
        case 0:
          rx = dx;
          ry = dy;
          break;
        case 1:
          rx = dy;
          ry = -dx;
          break;
        case 2:
          rx = -dx;
          ry = -dy;
          break;
        default:
          rx = -dy;
          ry = dx;
          break;
      }
      final double sx = _lastS * (_flip ? -1 : 1);
      return Offset(_imgW / 2 + rx / sx, _imgH / 2 + ry / _lastS);
    }

    final a = mapToImage(r.topLeft);
    final b = mapToImage(r.topRight);
    final c = mapToImage(r.bottomRight);
    final d = mapToImage(r.bottomLeft);
    final xs = [a.dx, b.dx, c.dx, d.dx];
    final ys = [a.dy, b.dy, c.dy, d.dy];
    return Rect.fromLTRB(xs.reduce(math.min), ys.reduce(math.min),
        xs.reduce(math.max), ys.reduce(math.max));
  }

  Future<void> _applyCrop() async {
    final cr = _cropRect;
    if (cr == null || _boxW <= 0) return;
    final r = Rect.fromLTWH(
        cr.left * _boxW, cr.top * _boxH, cr.width * _boxW, cr.height * _boxH);
    final src = _displayRectToImage(r);
    final int x0 = src.left.floor().clamp(0, _imgW - 1);
    final int y0 = src.top.floor().clamp(0, _imgH - 1);
    final int x1 = src.right.ceil().clamp(x0 + 1, _imgW);
    final int y1 = src.bottom.ceil().clamp(y0 + 1, _imgH);
    final int cw = x1 - x0, ch = y1 - y0;
    try {
      final bytes = await File(_sourcePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final recorder = ui.PictureRecorder();
      final canvas =
          Canvas(recorder, Rect.fromLTWH(0, 0, cw.toDouble(), ch.toDouble()));
      canvas.drawImageRect(
          frame.image,
          Rect.fromLTWH(
              x0.toDouble(), y0.toDouble(), cw.toDouble(), ch.toDouble()),
          Rect.fromLTWH(0, 0, cw.toDouble(), ch.toDouble()),
          Paint());
      final img = await recorder.endRecording().toImage(cw, ch);
      final bd = await img.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      img.dispose();
      final dir = await getTemporaryDirectory();
      final f = File(
          '${dir.path}/volna_crop_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(bd!.buffer.asUint8List());
      ui.Image? newTiny;
      try {
        final sc = await ui.instantiateImageCodec(await f.readAsBytes(),
            targetWidth: 128);
        final sf = await sc.getNextFrame();
        newTiny = sf.image;
      } catch (_) {}
      if (mounted) {
        setState(() {
          _sourcePath = f.path;
          _imgW = cw;
          _imgH = ch;
          _rot = 0;
          _flip = false;
          _strokes.clear();
          _blurStrokes.clear();
          _currentStroke = [];
          _currentBlur = [];
          _cropActive = false;
          _tool = 0;
          if (newTiny != null) _tiny = newTiny;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _cropActive = false);
    }
  }

  // ===== текст и стикеры =====
  Future<void> _addText() async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131622),
        title:
            const Text('Текст на фото', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
              hintText: 'Введите текст',
              hintStyle: TextStyle(color: Colors.white24)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена',
                  style: TextStyle(color: Colors.white38))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('Добавить',
                  style: TextStyle(color: Color(0xFF00F5D4)))),
        ],
      ),
    );
    if (res != null && res.trim().isNotEmpty && mounted) {
      setState(() => _items.add({
            'kind': 'text',
            'data': res.trim(),
            'dx': 0.5,
            'dy': 0.4,
            'scale': 1.0
          }));
    }
  }

  void _addEmoji(String e) {
    setState(() => _items
        .add({'kind': 'emoji', 'data': e, 'dx': 0.5, 'dy': 0.4, 'scale': 1.0}));
  }

  void _dragItem(int idx, DragUpdateDetails d, Size area) {
    final it = _items[idx];
    it['dx'] =
        ((it['dx'] as double) + d.delta.dx / area.width).clamp(0.05, 0.95);
    it['dy'] =
        ((it['dy'] as double) + d.delta.dy / area.height).clamp(0.05, 0.95);
    setState(() {});
  }

  // ===== сохранение и отправка =====
  Future<void> _send() async {
    String path = _sourcePath;
    try {
      final ctx = _boundKey.currentContext;
      if (ctx != null) {
        final rb = ctx.findRenderObject() as RenderRepaintBoundary;
        final img = await rb.toImage(pixelRatio: 2.0);
        final bd = await img.toByteData(format: ui.ImageByteFormat.png);
        img.dispose();
        final bytes = bd!.buffer.asUint8List();
        final dir = await getTemporaryDirectory();
        final f = File(
            '${dir.path}/volna_edit_${DateTime.now().millisecondsSinceEpoch}.png');
        await f.writeAsBytes(bytes);
        path = f.path;
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.pop(context, {'path': path, 'caption': _captionCtrl.text.trim()});
  }

  @override
  Widget build(BuildContext context) {
    if (_imgW == 0) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body:
            Center(child: CircularProgressIndicator(color: Color(0xFF00F5D4))),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ClipRect(
                child: LayoutBuilder(builder: (context, cons) {
                  final area = cons.biggest;
                  final int dw = _rot % 2 == 1 ? _imgH : _imgW;
                  final int dh = _rot % 2 == 1 ? _imgW : _imgH;
                  final double s = math.min(area.width / dw, area.height / dh);
                  final double boxW = dw * s;
                  final double boxH = dh * s;
                  _boxW = boxW;
                  _boxH = boxH;
                  _lastS = s;
                  return Center(
                    child: RepaintBoundary(
                      key: _boundKey,
                      child: SizedBox(
                        width: boxW,
                        height: boxH,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..rotateZ(_rot * math.pi / 2)
                                  ..scale(s * (_flip ? -1 : 1), s),
                                child: ColorFiltered(
                                  colorFilter: ColorFilter.matrix(_matrix()),
                                  child: SizedBox(
                                    width: _imgW.toDouble(),
                                    height: _imgH.toDouble(),
                                    child: Image.file(File(_sourcePath),
                                        fit: BoxFit.fill),
                                  ),
                                ),
                              ),
                            ),
                            Positioned.fill(
                              child: GestureDetector(
                                onPanStart: _onPanStart,
                                onPanUpdate: _onPanUpdate,
                                onPanEnd: _onPanEnd,
                                child: CustomPaint(
                                  painter: _StrokePainter(_strokes,
                                      _currentStroke, _brushColor, _brushWidth),
                                ),
                              ),
                            ),
                            // Слой «пиксельного» размытия поверх рисунка
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _BlurPainter(
                                      _blurStrokes,
                                      _currentBlur,
                                      _brushWidth,
                                      _tiny,
                                      _rot,
                                      _flip,
                                      s,
                                      _imgW,
                                      _imgH,
                                      _matrix()),
                                ),
                              ),
                            ),
                            for (int i = 0; i < _items.length; i++)
                              Positioned(
                                left: (_items[i]['dx'] as double) * boxW - 40,
                                top: (_items[i]['dy'] as double) * boxH - 30,
                                child: GestureDetector(
                                  onPanUpdate: (d) =>
                                      _dragItem(i, d, Size(boxW, boxH)),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    child: _items[i]['kind'] == 'text'
                                        ? Text(
                                            _items[i]['data'] as String,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 22,
                                              fontWeight: FontWeight.bold,
                                              shadows: [
                                                Shadow(
                                                    blurRadius: 6,
                                                    color: Colors.black54)
                                              ],
                                            ),
                                          )
                                        : Text(_items[i]['data'] as String,
                                            style:
                                                const TextStyle(fontSize: 34)),
                                  ),
                                ),
                              ),
                            if (_cropActive && _cropRect != null)
                              Positioned.fill(
                                child: _CropOverlay(
                                  boxW: boxW,
                                  boxH: boxH,
                                  initial: _cropRect!,
                                  onDone: (rect) {
                                    setState(() => _cropRect = rect);
                                    _applyCrop();
                                  },
                                  onCancel: () =>
                                      setState(() => _cropActive = false),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            if (_tool == 4)
              Container(
                color: const Color(0xFF0A0B10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _slider('Яркость', _brightness, -0.5, 0.5,
                        (v) => setState(() => _brightness = v)),
                    _slider('Контраст', _contrast, -1, 1,
                        (v) => setState(() => _contrast = v)),
                    _slider('Насыщенность', _saturation, -1, 1,
                        (v) => setState(() => _saturation = v)),
                  ],
                ),
              ),
            if (_tool == 1)
              Container(
                color: const Color(0xFF0A0B10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    _dot(const Color(0xFF00F5D4)),
                    _dot(Colors.redAccent),
                    _dot(Colors.orange),
                    _dot(Colors.yellow),
                    _dot(Colors.green),
                    _dot(Colors.white),
                    _dot(Colors.black),
                    Expanded(
                      child: Slider(
                        value: _brushWidth,
                        min: 2,
                        max: 20,
                        activeColor: const Color(0xFF00F5D4),
                        onChanged: (v) => setState(() => _brushWidth = v),
                      ),
                    ),
                  ],
                ),
              ),
            if (_tool == 6)
              Container(
                color: const Color(0xFF0A0B10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: _slider('Размер размытия', _brushWidth, 8, 60,
                    (v) => setState(() => _brushWidth = v)),
              ),
            if (_tool == 3)
              Container(
                color: const Color(0xFF0A0B10),
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final e in const [
                      '😂',
                      '🥰',
                      '😍',
                      '😎',
                      '🥳',
                      '🤩',
                      '😭',
                      '😡',
                      '👍',
                      '❤️',
                      '🔥',
                      '⚡',
                      '🎉',
                      '🎁',
                      '🙏',
                      '💀',
                      '🤡',
                      '👻',
                      '👾',
                      '🚀',
                      '💎',
                      '🌙',
                      '❄️'
                    ])
                      GestureDetector(
                        onTap: () => _addEmoji(e),
                        child: Center(
                            child:
                                Text(e, style: const TextStyle(fontSize: 28))),
                      ),
                  ]
                      .map((w) => Container(
                          width: 44, alignment: Alignment.center, child: w))
                      .toList(),
                ),
              ),
            // Поле подписи — сразу над панелью инструментов
            Container(
              color: const Color(0xFF0A0B10),
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
              child: TextField(
                controller: _captionCtrl,
                maxLines: 1,
                textInputAction: TextInputAction.done,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'Подпись к фото...',
                  hintStyle: TextStyle(color: Colors.white24),
                  border: InputBorder.none,
                ),
              ),
            ),
            // Панель инструментов: инструменты прокручиваются — кнопки не вылезают
            Container(
              color: const Color(0xFF0A0B10),
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Row(
                children: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('ОТМЕНА',
                          style: TextStyle(color: Colors.white54))),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _toolBtn(Icons.rotate_right_rounded, 0,
                              () => setState(() => _rot = (_rot + 1) % 4)),
                          _toolBtn(Icons.flip_rounded, 0,
                              () => setState(() => _flip = !_flip)),
                          _toolBtn(Icons.brush_rounded, 1,
                              () => setState(() => _tool = _tool == 1 ? 0 : 1)),
                          _toolBtn(Icons.text_fields_rounded, 2, () async {
                            setState(() => _tool = _tool == 2 ? 0 : 2);
                            if (_tool == 2) await _addText();
                          }),
                          _toolBtn(Icons.mood_rounded, 3,
                              () => setState(() => _tool = _tool == 3 ? 0 : 3)),
                          _toolBtn(Icons.tune_rounded, 4,
                              () => setState(() => _tool = _tool == 4 ? 0 : 4)),
                          _toolBtn(Icons.crop_rounded, 5, () {
                            setState(() {
                              _tool = _tool == 5 ? 0 : 5;
                              if (_tool == 5) {
                                _cropActive = true;
                                _cropRect ??=
                                    const Rect.fromLTWH(0.05, 0.05, 0.9, 0.9);
                              } else {
                                _cropActive = false;
                              }
                            });
                          }),
                          _toolBtn(Icons.blur_on_rounded, 6,
                              () => setState(() => _tool = _tool == 6 ? 0 : 6)),
                        ],
                      ),
                    ),
                  ),
                  // Кнопка-самолётик «отправить»
                  GestureDetector(
                    onTap: _send,
                    child: Container(
                      width: 44,
                      height: 44,
                      margin: const EdgeInsets.only(left: 4),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: [
                          Color(0xFF00F5D4),
                          Color(0xFF00D9C0),
                        ]),
                      ),
                      child: const Icon(Icons.send_rounded,
                          color: Color(0xFF0A0B10)),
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

  Widget _slider(
      String label, double v, double min, double max, ValueChanged<double> on) {
    return Row(
      children: [
        SizedBox(
            width: 110,
            child: Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 13))),
        Expanded(
          child: Slider(
              value: v,
              min: min,
              max: max,
              activeColor: const Color(0xFF00F5D4),
              onChanged: on),
        ),
      ],
    );
  }

  Widget _dot(Color c) {
    return GestureDetector(
      onTap: () => setState(() => _brushColor = c),
      child: Container(
        width: 26,
        height: 26,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white24)),
      ),
    );
  }

  Widget _toolBtn(IconData icon, int toolIdx, VoidCallback onTap) {
    final active = _tool == toolIdx && toolIdx != 0;
    return IconButton(
      icon:
          Icon(icon, color: active ? const Color(0xFF00F5D4) : Colors.white70),
      onPressed: onTap,
    );
  }
}

class _StrokePainter extends CustomPainter {
  final List<Map<String, dynamic>> strokes;
  final List<Offset> current;
  final Color currentColor;
  final double currentWidth;

  _StrokePainter(
      this.strokes, this.current, this.currentColor, this.currentWidth);

  void _drawStroke(Canvas canvas, List<Offset> pts, Color color, double width) {
    if (pts.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (pts.length == 1) {
      canvas.drawCircle(pts[0], width / 2, Paint()..color = color);
      return;
    }
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (int i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final st in strokes) {
      _drawStroke(canvas, (st['points'] as List).cast<Offset>(),
          st['color'] as Color, st['width'] as double);
    }
    if (current.isNotEmpty) {
      _drawStroke(canvas, current, currentColor, currentWidth);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePainter oldDelegate) => true;
}