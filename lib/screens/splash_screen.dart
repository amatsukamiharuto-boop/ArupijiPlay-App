import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/library_store.dart';
import '../services/settings_store.dart';
import 'home_shell.dart';
import 'onboarding_screen.dart';

// Warna dari spesifikasi. Dibuat lewat fromRGBO supaya alpha mudah diatur per frame.
Color _c(int rgb, [double a = 1]) =>
    Color.fromRGBO((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, a < 0 ? 0.0 : (a > 1 ? 1.0 : a));

const _bg = 0x12161D;
const _blue = 0x5BB8F0;
const _orange = 0xF2A65A;
const _light = 0xF5F8FC;
const _dark = 0x14181F;
const _gray = 0x8FA0B2;

double _seg(double t, double a, double b, [Curve curve = Curves.linear]) {
  if (t <= a) return 0.0;
  if (t >= b) return 1.0;
  return curve.transform((t - a) / (b - a));
}

class _Particle {
  const _Particle(this.x, this.y, this.size, this.speed, this.phase, this.warm, this.round);
  final double x, y, size, speed, phase;
  final bool warm, round;
}

/// Animasi pembuka native Flutter. Mode Full (2 babak) dipakai saat pertama kali dan saat diputar ulang
/// dari halaman Tentang. Mode Fast (1 babak) dipakai pada pembukaan berikutnya. Ketuk layar untuk melewati.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.replay = false});

  /// true = diputar ulang dari Tentang: selesai berarti kembali, bukan masuk ke beranda.
  final bool replay;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final bool _full;
  late final AnimationController _ctl;
  late final List<_Particle> _particles;
  bool _started = false;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<SettingsStore>();
    _full = widget.replay || !s.splashSeen;
    _ctl = AnimationController(vsync: this, duration: Duration(milliseconds: _full ? 3400 : 1500));
    final rnd = math.Random(7);
    _particles = List.generate(
      30,
      (i) => _Particle(rnd.nextDouble(), rnd.nextDouble(), 1 + rnd.nextDouble() * 2.6, 0.04 + rnd.nextDouble() * 0.09,
          rnd.nextDouble() * 6.28, rnd.nextDouble() < 0.22, rnd.nextDouble() < 0.4),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      // reduce motion: langsung ke tampilan akhir, sebentar saja
      _ctl.value = 0.9;
      Future<void>.delayed(const Duration(milliseconds: 500), _next);
    } else {
      _ctl.forward().whenComplete(_next);
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _next() {
    if (!mounted || _left) return;
    _left = true;
    final settings = context.read<SettingsStore>();
    if (!widget.replay && _full) settings.setSplashSeen(true);
    if (widget.replay) {
      Navigator.of(context).pop();
      return;
    }
    final seen = settings.onboardingDone || context.read<LibraryStore>().games.isNotEmpty;
    final Widget target = seen ? const HomeShell() : const OnboardingScreen();
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (_, __, ___) => target,
      transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _c(_bg),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _next, // ketuk di mana saja untuk melewati
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _ctl,
            builder: (_, __) => CustomPaint(
              size: Size.infinite,
              painter: _OpeningPainter(t: _ctl.value, full: _full, particles: _particles),
            ),
          ),
        ),
      ),
    );
  }
}

class _OpeningPainter extends CustomPainter {
  _OpeningPainter({required this.t, required this.full, required this.particles});
  final double t;
  final bool full;
  final List<_Particle> particles;

  // ------------------------------------------------------------------ bantu

  TextPainter _tp(String s, double size, FontWeight w, Color color, {double spacing = 0}) {
    return TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: size, fontWeight: w, color: color, letterSpacing: spacing, height: 1.0),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// Teks yang naik keluar dari ClipRect (translateY 95% ke 0%).
  void _reveal(Canvas c, TextPainter tp, double x, double y, double p) {
    if (p <= 0) return;
    c.save();
    c.clipRect(Rect.fromLTWH(x - 4, y - 2, tp.width + 8, tp.height + 4));
    tp.paint(c, Offset(x, y + tp.height * 0.95 * (1 - p)));
    c.restore();
  }

  void _glow(Canvas c, Offset at, double r, int rgb, double a) {
    if (a <= 0) return;
    final paint = Paint()
      ..shader = RadialGradient(colors: [_c(rgb, a), _c(rgb, 0)]).createShader(Rect.fromCircle(center: at, radius: r));
    c.drawCircle(at, r, paint);
  }

  // --------------------------------------------------------------- emblem RRAL

  /// Emblem 2x2: bingkai putih, garis silang, empat kotak R, R, A, L.
  /// [frameP] dan [crossP] = progres gambar garis. [tile] = skala tiap kotak.
  /// [blueMix] 1 = kotak R kanan atas masih biru (kilat), 0 = sudah putih.
  void _emblem(Canvas c, Offset ctr, double e, double alpha,
      {double frameP = 1, double crossP = 1, List<double> tile = const [1, 1, 1, 1], double blueMix = 0, double glow = 0}) {
    final stroke = e * 0.055;
    final rect = Rect.fromCenter(center: ctr, width: e - stroke, height: e - stroke);
    final line = Paint()
      ..color = _c(_light, alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    if (glow > 0) _glow(c, ctr, e * 1.1, _blue, glow * alpha);

    // bingkai: tergambar searah jarum jam
    final frame = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(e * 0.05)));
    final metric = frame.computeMetrics().first;
    c.drawPath(metric.extractPath(0, metric.length * frameP), line);
    // garis silang dari tengah ke luar
    final half = (e - stroke) / 2 * crossP;
    c.drawLine(Offset(ctr.dx - half, ctr.dy), Offset(ctr.dx + half, ctr.dy), line);
    c.drawLine(Offset(ctr.dx, ctr.dy - half), Offset(ctr.dx, ctr.dy + half), line);

    final tileSize = (e - 3 * stroke) / 2;
    const letters = ['R', 'R', 'A', 'L'];
    for (var k = 0; k < 4; k++) {
      final sc = tile[k];
      if (sc <= 0) continue;
      final col = k % 2, row = k ~/ 2;
      final tl = Offset(ctr.dx - e / 2 + stroke + col * (tileSize + stroke), ctr.dy - e / 2 + stroke + row * (tileSize + stroke));
      final tc = tl + Offset(tileSize / 2, tileSize / 2);
      final accent = k == 1; // R kanan atas: kotak aksen
      Color fill, ink;
      if (accent) {
        final m = blueMix.clamp(0.0, 1.0);
        fill = Color.lerp(_c(_light, alpha), _c(_blue, alpha), m)!;
        ink = _c(_dark, alpha);
      } else {
        fill = _c(_dark, alpha);
        ink = _c(_light, alpha);
      }
      c.save();
      c.translate(tc.dx, tc.dy);
      c.scale(sc);
      final r = Rect.fromCenter(center: Offset.zero, width: tileSize, height: tileSize);
      c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(e * 0.025)), Paint()..color = fill);
      final tp = _tp(letters[k], tileSize * 0.74, FontWeight.w900, ink);
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
      c.restore();
    }
  }

  // ------------------------------------------------------------------ gamepad

  Path _padPath(Offset ctr, double w) {
    final h = w * 0.46;
    final body = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: w, height: h), Radius.circular(h * 0.5)));
    final gl = Path()..addOval(Rect.fromCenter(center: ctr + Offset(-w * 0.27, h * 0.38), width: w * 0.30, height: h * 0.95));
    final gr = Path()..addOval(Rect.fromCenter(center: ctr + Offset(w * 0.27, h * 0.38), width: w * 0.30, height: h * 0.95));
    return Path.combine(PathOperation.union, Path.combine(PathOperation.union, body, gl), gr);
  }

  /// Gamepad biru. Mengembalikan posisi tombol oranye supaya efek klik bisa dipancarkan dari sana.
  Offset _gamepad(Canvas c, Offset ctr, double w, double alpha, {double sheen = -1, double orangeGlow = 0}) {
    final path = _padPath(ctr, w);
    _glow(c, ctr, w * 0.75, _blue, 0.16 * alpha);
    c.drawPath(path, Paint()..color = _c(_blue, alpha));
    c.save();
    c.clipPath(path);
    // bayangan dalam tipis di bagian bawah
    final shade = Rect.fromLTWH(ctr.dx - w, ctr.dy + w * 0.12, w * 2, w * 0.4);
    c.drawRect(
      shade,
      Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_c(0x000000, 0), _c(0x1A5E9A, 0.35 * alpha)])
            .createShader(shade),
    );
    // sapuan cahaya diagonal, terbatas di siluet gamepad
    if (sheen >= 0 && sheen <= 1) {
      final x = ctr.dx - w * 0.8 + sheen * w * 1.6;
      final band = Path()
        ..moveTo(x - w * 0.10, ctr.dy - w * 0.4)
        ..lineTo(x + w * 0.10, ctr.dy - w * 0.4)
        ..lineTo(x - w * 0.02, ctr.dy + w * 0.5)
        ..lineTo(x - w * 0.22, ctr.dy + w * 0.5)
        ..close();
      c.drawPath(band, Paint()..color = _c(0xFFFFFF, 0.38 * alpha));
    }
    c.restore();

    final ink = Paint()..color = _c(_dark, alpha);
    // d-pad
    final dp = ctr + Offset(-w * 0.27, -w * 0.01);
    final arm = w * 0.052, len = w * 0.17;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: dp, width: len, height: arm), Radius.circular(arm * 0.3)), ink);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: dp, width: arm, height: len), Radius.circular(arm * 0.3)), ink);
    // select dan start
    for (final dx in [-0.07, 0.05]) {
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: ctr + Offset(w * dx, w * 0.01), width: w * 0.07, height: w * 0.022), Radius.circular(w * 0.011)),
        ink,
      );
    }
    // tombol aksi: tiga gelap, satu oranye di kanan atas
    final bc = ctr + Offset(w * 0.24, -w * 0.01);
    final br = w * 0.048;
    for (final o in [Offset(-w * 0.075, 0), Offset(w * 0.075, 0), Offset(0, w * 0.075)]) {
      c.drawCircle(bc + o, br, ink);
    }
    final orange = bc + Offset(0, -w * 0.075);
    if (orangeGlow > 0) _glow(c, orange, w * 0.22, _orange, orangeGlow * alpha);
    c.drawCircle(orange, br, Paint()..color = _c(_orange, alpha));
    return orange;
  }

  // ------------------------------------------------------------------- lukis

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final u = math.min(w, h * 0.62); // satuan ukuran, supaya pas di portrait dan landscape
    final cx = w / 2;

    canvas.drawRect(Offset.zero & size, Paint()..color = _c(_bg));
    _background(canvas, size, u);

    // tanda siku di pojok area aman
    final tickIn = _seg(t, 0, 0.11, Curves.easeOutCubic);
    final tick = Paint()
      ..color = _c(_blue, 0.35 * tickIn)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final m = 22.0 - (1 - tickIn) * 10;
    const len = 16.0;
    for (final sx in [0, 1]) {
      for (final sy in [0, 1]) {
        final x = sx == 0 ? m : w - m;
        final y = sy == 0 ? m + 24 : h - m - 24;
        final dx = sx == 0 ? len : -len;
        final dy = sy == 0 ? len : -len;
        canvas.drawLine(Offset(x, y), Offset(x + dx, y), tick);
        canvas.drawLine(Offset(x, y), Offset(x, y + dy), tick);
      }
    }
    if (_seg(t, 0, 0.1) <= 0) return;

    final emblemC = Offset(cx, h * 0.40);
    final e = u * 0.34;

    if (full) {
      _act1(canvas, emblemC, e);
      _act2(canvas, emblemC, e, size);
    }
    _act3(canvas, size, u);
  }

  void _background(Canvas c, Size s, double u) {
    final w = s.width, h = s.height;
    // vignette gelap di tepi
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = RadialGradient(center: const Alignment(0, -0.1), radius: 1.1, colors: [_c(0x000000, 0), _c(0x080A0E, 0.85)])
            .createShader(Offset.zero & s),
    );
    // grid tipis bergerak pelan ke bawah
    final gp = Paint()
      ..color = _c(_blue, 0.036)
      ..strokeWidth = 1;
    const step = 34.0;
    final off = (t * 40) % step;
    for (var y = -step + off; y < h; y += step) {
      c.drawLine(Offset(0, y), Offset(w, y), gp);
    }
    for (var x = 0.0; x < w; x += step) {
      c.drawLine(Offset(x, 0), Offset(x, h), gp);
    }
    // glow biru di tengah (sedikit di atas), glow oranye lembut di kanan bawah
    final blueA = 0.20 + 0.06 * math.sin(t * 6.28);
    _glow(c, Offset(w / 2, h * 0.40), u * 0.95, _blue, blueA * _seg(t, 0, 0.12));
    _glow(c, Offset(w * 0.86, h * 0.82), u * 0.8, _orange, 0.10 * _seg(t, 0.3, 0.7));
    // partikel
    for (final p in particles) {
      final y = ((p.y - t * p.speed * 3.2) % 1.0 + 1.0) % 1.0;
      final tw = 0.5 + 0.5 * math.sin(t * 9 + p.phase);
      final col = _c(p.warm ? _orange : _blue, (0.12 + 0.35 * tw) * _seg(t, 0, 0.1));
      final pos = Offset(p.x * w, y * h);
      if (p.round) {
        c.drawCircle(pos, p.size, Paint()..color = col);
      } else {
        c.drawRect(Rect.fromCenter(center: pos, width: p.size * 1.6, height: p.size * 1.6), Paint()..color = col);
      }
    }
  }

  // Babak 1: HITOYA Interactive (hanya mode Full)
  void _act1(Canvas c, Offset ctr, double e) {
    final out = _seg(t, 0.38, 0.45, Curves.easeInCubic);
    final alpha = 1 - out;
    if (alpha <= 0) return;
    final scale = 1.0 - 0.18 * out;

    c.save();
    c.translate(ctr.dx, ctr.dy);
    c.scale(scale);
    c.translate(-ctr.dx, -ctr.dy);

    double tile(double a, double b) => _seg(t, a, b, Curves.easeOutBack);
    final blueMix = 1 - _seg(t, 0.12, 0.19, Curves.easeOut);
    final flash = _seg(t, 0.08, 0.14) * (1 - _seg(t, 0.14, 0.24));
    _emblem(c, ctr, e, alpha,
        frameP: _seg(t, 0.02, 0.12, Curves.easeOutQuint),
        crossP: _seg(t, 0.04, 0.12, Curves.easeOutQuint),
        tile: [tile(0.05, 0.11), tile(0.08, 0.14), tile(0.10, 0.16), tile(0.12, 0.18)],
        blueMix: blueMix,
        glow: 0.5 * flash);

    // garis aksen gradien melebar dari tengah
    final lineP = _seg(t, 0.13, 0.21, Curves.easeOutQuint);
    final ly = ctr.dy + e * 0.62;
    final lw = e * 1.5 * lineP;
    if (lineP > 0) {
      final lr = Rect.fromCenter(center: Offset(ctr.dx, ly), width: math.max(lw, 1.0), height: 2.4);
      c.drawRRect(
        RRect.fromRectAndRadius(lr, const Radius.circular(2)),
        Paint()..shader = LinearGradient(colors: [_c(_blue, alpha), _c(0x9EE1FF, alpha), _c(_orange, alpha)]).createShader(lr),
      );
    }

    // HITOYA dan Interactive naik keluar dari clip, subtitle menyusul
    final fs = e * 0.27;
    final a = _tp('HITOYA', fs, FontWeight.w800, _c(_light, alpha), spacing: 0.5);
    final b = _tp(' Interactive', fs, FontWeight.w700, _c(_light, alpha * 0.92));
    final total = a.width + b.width;
    final tx = ctr.dx - total / 2;
    final ty = ly + e * 0.16;
    _reveal(c, a, tx, ty, _seg(t, 0.14, 0.24, Curves.easeOutQuint));
    _reveal(c, b, tx + a.width, ty, _seg(t, 0.16, 0.26, Curves.easeOutQuint));
    final sub = _tp("RPG Maker & Ren'py Launcher", e * 0.105, FontWeight.w500, _c(_gray, alpha), spacing: 1.4);
    _reveal(c, sub, ctr.dx - sub.width / 2, ty + fs * 1.25, _seg(t, 0.19, 0.28, Curves.easeOutQuint));

    // kilau diagonal menyapu emblem dan tulisan
    final sh = _seg(t, 0.23, 0.34, Curves.easeInOut);
    if (sh > 0 && sh < 1) {
      final area = Rect.fromLTRB(ctr.dx - e * 1.3, ctr.dy - e * 0.55, ctr.dx + e * 1.3, ty + fs * 2.2);
      c.save();
      c.clipRect(area);
      final x = area.left - 60 + sh * (area.width + 120);
      final band = Path()
        ..moveTo(x, area.top)
        ..lineTo(x + 46, area.top)
        ..lineTo(x + 14, area.bottom)
        ..lineTo(x - 32, area.bottom)
        ..close();
      c.drawPath(band, Paint()..color = _c(0xD8F0FF, 0.16 * alpha));
      c.restore();
    }
    c.restore();
  }

  // Babak 2: tiga cincin dari tengah emblem
  void _act2(Canvas c, Offset ctr, double e, Size s) {
    final p = _seg(t, 0.39, 0.55);
    if (p <= 0 || p >= 1) return;
    final maxR = math.min(s.width, s.height) * 0.46;
    final fade = 1 - Curves.easeIn.transform(p);

    _glow(c, ctr, e * (0.9 + 1.4 * Curves.easeOutCubic.transform(p)), 0xFFFFFF, 0.28 * (1 - p));
    void ring(double delay, int rgb, double w0, double w1, double alpha) {
      final q = ((p - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (q <= 0) return;
      final r = e * 0.45 + (maxR - e * 0.45) * Curves.easeOutCubic.transform(q);
      final f = 1 - Curves.easeIn.transform(q);
      c.drawCircle(
        ctr,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w0 + (w1 - w0) * q
          ..color = _c(rgb, alpha * f),
      );
    }

    ring(0.0, _blue, 10, 1, 0.9);
    ring(0.10, _orange, 6, 0.8, 0.85);
    ring(0.04, 0xFFFFFF, 16, 1, 0.5 * fade);
  }

  // Babak 3: ArupijiPlay. Mode Fast hanya memakai babak ini, dengan interval yang dipadatkan.
  void _act3(Canvas c, Size s, double u) {
    final w = s.width, h = s.height;
    final cx = w / 2;
    // interval waktu per elemen, berbeda antara Full dan Fast (sesuai spesifikasi)
    final gA = full ? 0.46 : 0.00, gB = full ? 0.58 : 0.25;
    final pA = full ? 0.53 : 0.19, pB = full ? 0.66 : 0.44;
    final wA = full ? 0.50 : 0.07, wB = full ? 0.68 : 0.33;
    final bA = full ? 0.60 : 0.13, bB = full ? 0.86 : 0.83;
    final dA = full ? 0.62 : 0.15, dB = full ? 0.74 : 0.35;

    final padP = _seg(t, gA, gB, Curves.easeOutBack);
    final padFade = _seg(t, gA, gA + (gB - gA) * 0.5, Curves.easeOut);
    if (padFade <= 0) return;

    final padW = u * 0.62;
    final settled = t > gB;
    final float = settled ? math.sin(t * 7.5) * 4 : 0.0;
    final pc = Offset(cx, h * 0.385 + float);
    final pp = padP.clamp(0.0, 1.0);
    final scale = 0.45 + 0.55 * padP;
    final rot = -0.122 * (1 - pp); // -7 derajat ke 0

    final pulse = _seg(t, pA, pB);
    final sheenP = _seg(t, full ? 0.57 : pA, full ? 0.68 : pB, Curves.easeInOut);
    final glowAmt = pulse > 0 ? 0.55 * (1 - (pulse - 0.3).abs() * 1.4).clamp(0.0, 1.0) : 0.0;

    c.save();
    c.translate(pc.dx, pc.dy + (1 - pp) * 14);
    c.rotate(rot);
    c.scale(scale);
    final orange = _gamepad(c, Offset.zero, padW, padFade,
        sheen: (sheenP > 0 && sheenP < 1) ? sheenP : -1.0, orangeGlow: glowAmt);
    c.restore();

    // kilatan dan riak oranye dari tombol oranye
    if (pulse > 0 && pulse < 1) {
      final ox = orange.dx * scale, oy = orange.dy * scale;
      final oc = Offset(
        pc.dx + ox * math.cos(rot) - oy * math.sin(rot),
        pc.dy + (1 - pp) * 14 + ox * math.sin(rot) + oy * math.cos(rot),
      );
      final r = padW * (0.05 + 0.34 * Curves.easeOutCubic.transform(pulse));
      c.drawCircle(
        oc,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2 * (1 - pulse) + 0.6
          ..color = _c(_orange, 0.9 * (1 - pulse)),
      );
      _glow(c, oc, padW * 0.16, 0xFFD9A8, 0.8 * (1 - pulse));
    }

    // wordmark: Arupiji putih, Play biru dengan sedikit glow
    final fs = u * 0.118;
    final a = _tp('Arupiji', fs, FontWeight.w800, _c(_light), spacing: -0.4);
    final b = _tp('Play', fs, FontWeight.w800, _c(_blue), spacing: -0.4);
    final wy = h * 0.385 + padW * 0.40;
    final wx = cx - (a.width + b.width) / 2;
    final wp = _seg(t, wA, wB, Curves.easeOutQuint);
    if (wp > 0) {
      _glow(c, Offset(wx + a.width + b.width * 0.5, wy + fs * 0.55), fs * 1.5, _blue, 0.16 * wp);
    }
    _reveal(c, a, wx, wy, wp);
    _reveal(c, b, wx + a.width, wy, wp);
    final tag = _tp('Launcher game RPG Maker', u * 0.043, FontWeight.w600, _c(_gray), spacing: 0.4);
    _reveal(c, tag, cx - tag.width / 2, wy + fs * 1.18, _seg(t, wA + 0.04, wB + 0.03, Curves.easeOutQuint));

    // progress bar kapsul dengan titik kilat di ujung depan
    final bp = _seg(t, bA, bB, Curves.easeInOut);
    final fadeIn = _seg(t, bA, bA + 0.06);
    if (fadeIn > 0) {
      final bw = u * 0.62;
      const bh = 5.0;
      final by = wy + fs * 1.18 + u * 0.043 * 2.6;
      final track = RRect.fromRectAndRadius(Rect.fromLTWH(cx - bw / 2, by, bw, bh), const Radius.circular(3));
      c.drawRRect(track, Paint()..color = _c(0xFFFFFF, 0.09 * fadeIn));
      final fw = bw * bp;
      if (fw > 1) {
        final fill = RRect.fromRectAndRadius(Rect.fromLTWH(cx - bw / 2, by, fw, bh), const Radius.circular(3));
        c.drawRRect(
          fill,
          Paint()
            ..shader = const LinearGradient(colors: [Color(0xFF3D9CE0), Color(0xFF5BB8F0), Color(0xFF9AE0FF), Color(0xFFF2A65A)])
                .createShader(Rect.fromLTWH(cx - bw / 2, by, bw, bh)),
        );
        final tip = Offset(cx - bw / 2 + fw, by + bh / 2);
        _glow(c, tip, 14, 0xFFE9C8, 0.85 * fadeIn);
        c.drawCircle(tip, 2.4, Paint()..color = _c(0xFFFFFF, 0.95));
      }
      final label = bp < 0.35 ? 'INITIALIZING' : (bp < 0.97 ? 'LOADING LIBRARY' : 'READY');
      final lp = _tp(label, u * 0.027, FontWeight.w600, _c(_gray, 0.9 * fadeIn), spacing: 2.4);
      lp.paint(c, Offset(cx - lp.width / 2, by + bh + 12));
    }

    // tanda tangan developer di area aman bawah
    final dp = _seg(t, dA, dB, Curves.easeOutCubic);
    if (dp > 0) {
      final base = h - math.max(64.0, h * 0.075);
      final lab = _tp('DEVELOPED BY', u * 0.024, FontWeight.w600, _c(_gray, dp), spacing: 3.2);
      lab.paint(c, Offset(cx - lab.width / 2, base - (1 - dp) * 8));
      final name = _tp('HITOYA Interactive', u * 0.05, FontWeight.w700, _c(_light, dp));
      final mini = u * 0.075;
      final rowW = mini + 10 + name.width;
      final rx = cx - rowW / 2;
      final ry = base + lab.height + 8 - (1 - dp) * 8;
      _emblem(c, Offset(rx + mini / 2, ry + mini / 2 + 1), mini, dp);
      name.paint(c, Offset(rx + mini + 10, ry + mini / 2 - name.height / 2 + 1));
    }
  }

  @override
  bool shouldRepaint(covariant _OpeningPainter old) => old.t != t || old.full != full;
}
