import 'dart:math' as math;
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/i18n_service.dart';

enum BodyAnimal {
  lion, bison, elephant, panther, wolf, bear, cheetah, lynx, otter, deer, hare
}

/// The three shapes are purely visual sublevels of an existing adult cell.
/// They are not clinical cut-offs or new diagnoses.
enum AnimalVariant { base, moderate, pronounced }

class BodyTypeAnimal extends StatelessWidget {
  const BodyTypeAnimal({
    super.key, required this.row, required this.col,
    required this.bodyTypeKey, required this.bmi, required this.fatPercent,
    required this.fatLow, required this.fatHigh, this.age,
  });
  final int row, col;
  final String bodyTypeKey;
  final double bmi, fatPercent, fatLow, fatHigh;
  final int? age;

  static BodyAnimal? animalFor(int row, int col, {int? age}) {
    if (age != null && age < 18) return null;
    if (row < 0 || row > 3 || col < 0 || col > 2) return null;
    final index = row * 3 + col;
    return index < BodyAnimal.values.length ? BodyAnimal.values[index] : null;
  }

  static double _progress(double value, double start, double end) {
    if (!value.isFinite || !start.isFinite || !end.isFinite || start == end) {
      return 0;
    }
    return ((value - start) / (end - start)).clamp(0.0, 1.0).toDouble();
  }

  /// Preserve the original thresholds; for unbounded extreme cells use
  /// illustrative limits (BMI 12/40 and fat 0/60) and clamp beyond them.
  static AnimalVariant variantFor({
    required int row, required int col, required double bmi,
    required double fatPercent, required double fatLow, required double fatHigh,
  }) {
    if (row < 0 || row > 3 || col < 0 || col > 2 ||
        !bmi.isFinite || !fatPercent.isFinite ||
        !fatLow.isFinite || !fatHigh.isFinite || fatLow >= fatHigh ||
        fatLow <= 0 || fatHigh >= 60) return AnimalVariant.base;
    final bmiDepth = switch (row) {
      0 => _progress(bmi, 24.9, 40),
      1 => _progress(bmi, 21.7, 24.9),
      2 => _progress(bmi, 21.7, 18.5),
      _ => _progress(bmi, 18.5, 12),
    };
    final fatDepth = switch (col) {
      0 => _progress(fatPercent, fatLow, 0),
      1 => _progress(fatPercent, fatLow, fatHigh),
      _ => _progress(fatPercent, fatHigh, 60),
    };
    final depth = (bmiDepth + fatDepth) / 2;
    if (depth < 1 / 3) return AnimalVariant.base;
    if (depth < 2 / 3) return AnimalVariant.moderate;
    return AnimalVariant.pronounced;
  }

  static const _names = {
    'en': ['Lion','Bison','Elephant','Panther','Wolf','Bear','Cheetah','Lynx','Otter','Deer','Hare'],
    'ru': ['Лев','Бизон','Слон','Пантера','Волк','Медведь','Гепард','Рысь','Выдра','Олень','Заяц'],
    'he': ['אריה','ביזון','פיל','פנתר','זאב','דוב','ברדלס','שונר','לוטרה','אייל','ארנבת'],
    'pt': ['Leão','Bisão','Elefante','Pantera','Lobo','Urso','Guepardo','Lince','Lontra','Cervo','Lebre'],
    'es': ['León','Bisonte','Elefante','Pantera','Lobo','Oso','Guepardo','Lince','Nutria','Ciervo','Liebre'],
    'fr': ['Lion','Bison','Éléphant','Panthère','Loup','Ours','Guépard','Lynx','Loutre','Cerf','Lièvre'],
  };

  static String animalName(BodyAnimal animal, String language) =>
      (_names[language] ?? _names['en']!)[animal.index];

  static const _childNotes = {
    'en': 'Adult body-type categories are not applied to children.',
    'ru': 'Взрослая классификация телосложения не применяется к детям.',
    'he': 'סיווג מבנה הגוף למבוגרים אינו מיושם על ילדים.',
    'pt': 'As categorias de adultos não se aplicam a crianças.',
    'es': 'Las categorías de adultos no se aplican a niños.',
    'fr': 'Les catégories adultes ne concernent pas les enfants.',
  };

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final language = I18nService.currentLanguage;
    final active = animalFor(row, col, age: age);
    final child = age != null && age! < 18;
    final variant = variantFor(row: row, col: col, bmi: bmi,
      fatPercent: fatPercent, fatLow: fatLow, fatHigh: fatHigh);
    return Column(
      key: const ValueKey('body-type-animal-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < 4; r++) ...[
          if (r != 0) const SizedBox(height: 6),
          Row(
            textDirection: TextDirection.ltr, // fixed original fat/BMI axis order
            children: [
              for (var c = 0; c < 3; c++) ...[
                if (c != 0) const SizedBox(width: 6),
                Expanded(child: _cell(r, c, active, variant, language)),
              ],
            ],
          ),
        ],
        if (child) ...[
          const SizedBox(height: 10),
          Text(_childNotes[language] ?? _childNotes['en']!,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
        ],
      ],
    );
  }

  Widget _cell(int r, int c, BodyAnimal? active, AnimalVariant variant, String language) {
    final i = r * 3 + c;
    final animal = i < BodyAnimal.values.length ? BodyAnimal.values[i] : null;
    final selected = animal != null && animal == active;
    final emptySelected = age != null && age! < 18 ? false :
        animal == null && row == r && col == c;
    final highlight = selected || emptySelected;
    return Semantics(
      selected: highlight,
      label: animal == null ? null : animalName(animal, language),
      child: AspectRatio(
        aspectRatio: 1.35,
        child: Container(
          key: ValueKey('body-type-cell-$r-$c'),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: highlight
                ? AppColors.blue
                : Color.alphaBlend(AppColors.blue.withValues(alpha: AppColors.dark ? .12 : .07), AppColors.bgCard),
            borderRadius: BorderRadius.circular(12),
          ),
          child: animal == null
              ? const SizedBox.shrink()
              : AnimalIllustration(
                  animal: animal,
                  variant: selected ? variant : AnimalVariant.base,
                  selected: selected,
                ),
        ),
      ),
    );
  }
}

/// Render the approved transparent low-poly atlas in the current theme.
/// All 33 combinations use independently tuned torso geometry for each species,
/// preserving the head, feet, and extremities rather than scaling the image.
class AnimalIllustration extends StatelessWidget {
  const AnimalIllustration({super.key, required this.animal,
    this.variant = AnimalVariant.base, this.selected = false});
  final BodyAnimal animal;
  final AnimalVariant variant;
  final bool selected;
  static const assetPath = 'assets/images/body_animals.webp';
  static Future<ui.Image>? _atlas;

  static Future<ui.Image> loadAtlas() {
    return _atlas ??= _decode();
  }

  static Future<ui.Image> _decode() async {
    final data = await rootBundle.load(assetPath);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    try {
      final original = (await codec.getNextFrame()).image;
      try {
        final data = await original.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data == null) throw StateError('Unable to read animal atlas');
        final rgba = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        removeWhiteMatte(rgba, original.width, original.height);
        final ready = Completer<ui.Image>();
        ui.decodeImageFromPixels(rgba, original.width, original.height,
          ui.PixelFormat.rgba8888, ready.complete);
        return await ready.future;
      } finally { original.dispose(); }
    } finally {
      codec.dispose();
    }
  }

  /// The original WebP is opaque white, despite its intended transparent
  /// appearance. Remove only near-white background connected to cell edges;
  /// preserve the original low-poly animal shading and internal highlights.
  static void removeWhiteMatte(Uint8List rgba, int width, int height) {
    final cw = width ~/ 3, ch = height ~/ 4;
    final seen = Uint8List(width * height);
    final queue = <int>[];
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 3; col++) {
        final x0 = col * cw, y0 = row * ch;
        final x1 = col == 2 ? width : x0 + cw;
        final y1 = row == 3 ? height : y0 + ch;
        queue.clear();
        void visit(int x, int y) {
          if (x < x0 || x >= x1 || y < y0 || y >= y1) return;
          final i = y * width + x;
          if (seen[i] != 0) return;
          seen[i] = 1;
          final o = i * 4;
          final lo = math.min(rgba[o], math.min(rgba[o+1], rgba[o+2]));
          final hi = math.max(rgba[o], math.max(rgba[o+1], rgba[o+2]));
          if (rgba[o+3] == 0 || (lo >= 220 && hi - lo <= 22)) {
            rgba[o] = rgba[o+1] = rgba[o+2] = rgba[o+3] = 0;
            queue.add(i);
          }
        }
        for (var x = x0; x < x1; x++) { visit(x,y0); visit(x,y1-1); }
        for (var y = y0; y < y1; y++) { visit(x0,y); visit(x1-1,y); }
        for (var n = 0; n < queue.length; n++) {
          final i = queue[n], x = i % width, y = i ~/ width;
          visit(x-1,y); visit(x+1,y); visit(x,y-1); visit(x,y+1);
        }
      }
    }
  }

  /// Tint the low-poly shading, not its alpha mask, to a theme-derived palette.
  static ColorFilter paletteFilter(Color accent, Color surface, bool selected) {
    final low = selected ? Color.lerp(accent, Colors.black, .48)! : Color.lerp(accent, Colors.black, AppColors.dark ? .28 : .12)!;
    final high = selected ? Colors.white : Color.lerp(accent, Colors.white, AppColors.dark ? .38 : .60)!;
    final lr = low.r * 255, lg = low.g * 255, lb = low.b * 255;
    final dr = high.r * 255 - lr, dg = high.g * 255 - lg, db = high.b * 255 - lb;
    return ColorFilter.matrix([
      .2126 * dr / 255, .7152 * dr / 255, .0722 * dr / 255, 0, lr,
      .2126 * dg / 255, .7152 * dg / 255, .0722 * dg / 255, 0, lg,
      .2126 * db / 255, .7152 * db / 255, .0722 * db / 255, 0, lb,
      0, 0, 0, 1, 0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final filter = paletteFilter(AppColors.blue, AppColors.bgCard, selected);
    return FutureBuilder<ui.Image>(
      future: loadAtlas(),
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return CustomPaint(
            key: ValueKey('animal-${animal.name}-${variant.name}'),
            painter: AnimalVariantPainter(atlas: snapshot.data!, animal: animal,
              variant: variant, filter: filter),
            child: const SizedBox.expand(),
          );
        }
        return const SizedBox.expand();
      },
    );
  }
}

class AnimalVariantPainter extends CustomPainter {
  const AnimalVariantPainter({required this.atlas, required this.animal,
    required this.variant, required this.filter});
  final ui.Image atlas;
  final BodyAnimal animal;
  final AnimalVariant variant;
  final ColorFilter filter;

  // (torso center x, half-width, upper y, belly y), in cell coordinates.
  // These match the poses of the eleven illustrations in the approved atlas.
  static const _torso = [
    (.47, .27, .28, .66), // lion
    (.44, .30, .17, .69), // bison
    (.43, .30, .23, .68), // elephant
    (.53, .28, .27, .65), // panther
    (.48, .24, .30, .67), // wolf
    (.46, .34, .20, .73), // bear
    (.49, .25, .31, .65), // cheetah
    (.46, .25, .26, .70), // lynx
    (.54, .30, .44, .78), // otter
    (.49, .22, .37, .72), // deer
    (.50, .21, .45, .79), // hare
  ];

  /// Signed deformation amount. Lean species get a progressively narrower
  /// torso; the remaining species become progressively fuller.
  static double amplitude(BodyAnimal animal, AnimalVariant variant) {
    final thin = {BodyAnimal.cheetah, BodyAnimal.deer, BodyAnimal.hare,
      BodyAnimal.panther}.contains(animal);
    final amount = [0.0, .085, .17][variant.index];
    return thin ? -amount : amount;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final cw = atlas.width / 3, ch = atlas.height / 4;
    final srcX = animal.index % 3 * cw, srcY = animal.index ~/ 3 * ch;
    final scale = math.min(size.width / cw, size.height / ch);
    final w = cw * scale, h = ch * scale;
    final paint = Paint()..filterQuality = FilterQuality.low..colorFilter = filter;
    canvas.save();
    canvas.translate((size.width - w) / 2, (size.height - h) / 2);
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h));

    final delta = amplitude(animal, variant);
    if (delta == 0) {
      canvas.drawImageRect(atlas, Rect.fromLTWH(srcX, srcY, cw, ch),
        Rect.fromLTWH(0, 0, w, h), paint);
    } else {
      final (center, half, top, belly) = _torso[animal.index];
      // Smooth localized warp. Each source column retains head and foot
      // anchors while the belly and upper torso move independently.
      final strips = cw.round();
      for (var i = 0; i < strips; i++) {
        final x0 = i / strips;
        final x1 = (i + 1) / strips;
        final distance = ((x0 + x1) / 2 - center).abs() / half;
        final influence = distance >= 1 ? 0.0 :
          math.pow(math.cos(distance * math.pi / 2), 2).toDouble();
        final shift = delta * influence;
        final newTop = (top - shift * .20).clamp(.03, belly - .06).toDouble();
        final newBelly = (belly + shift * .83).clamp(newTop + .06, .95).toDouble();
        final srcYEdges = [0.0, top, belly, 1.0];
        final dstYEdges = [0.0, newTop, newBelly, 1.0];
        for (var j = 0; j < 3; j++) {
          canvas.drawImageRect(atlas,
            Rect.fromLTRB(srcX + x0 * cw, srcY + srcYEdges[j] * ch,
              srcX + x1 * cw, srcY + srcYEdges[j + 1] * ch),
            Rect.fromLTRB(x0 * w, dstYEdges[j] * h, x1 * w, dstYEdges[j + 1] * h),
            paint);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant AnimalVariantPainter oldDelegate) =>
      oldDelegate.atlas != atlas || oldDelegate.animal != animal ||
      oldDelegate.variant != variant || oldDelegate.filter != filter;
}
