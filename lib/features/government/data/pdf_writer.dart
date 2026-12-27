import 'dart:typed_data';

/// Just enough PDF for a printed report: A4 pages with Helvetica text, lines
/// and filled boxes. The fonts are built into every PDF reader, so nothing is
/// embedded and the project needs no extra package.
///
/// Positions are in points (72 to the inch) from the top left.
class PdfWriter {
  static const width = 595.0;
  static const height = 842.0;

  final _pages = <StringBuffer>[];

  /// The page being drawn on.
  late StringBuffer _page;

  int get pageCount => _pages.length;

  void addPage() => _pages.add(_page = StringBuffer());

  /// Writes one line with its baseline at [y]. With [right] the text ends at
  /// [x] instead of starting there.
  void text(String s, double x, double y, {double size = 9, bool bold = false, int colour = 0x1F2A1D, bool right = false}) {
    final left = right ? x - measure(s, size) : x;
    _page
      ..write('BT ${_rgb(colour)} rg /F${bold ? 2 : 1} $size Tf ')
      ..write('${_n(left)} ${_n(height - y)} Td (${_escape(s)}) Tj ET\n');
  }

  void box(double x, double y, double w, double h, int colour) =>
      _page.write('${_rgb(colour)} rg ${_n(x)} ${_n(height - y - h)} ${_n(w)} ${_n(h)} re f\n');

  void line(double x1, double x2, double y, {int colour = 0xDADED6}) => box(x1, y, x2 - x1, 0.6, colour);

  /// Page numbers and the privacy note, once every page exists.
  void footers() {
    for (var i = 0; i < _pages.length; i++) {
      _page = _pages[i];
      text('Groups of fewer than 5 trips are hidden to protect privacy.', 40, height - 28, size: 8, colour: 0x5A6456);
      text('Page ${i + 1} of ${_pages.length}', width - 40, height - 28, size: 8, colour: 0x5A6456, right: true);
    }
  }

  /// Width of [s] in Helvetica. Bold is a little wider.
  static double measure(String s, double size) {
    var total = 0;
    for (final c in _bytes(s)) {
      total += c >= 32 && c < 127 ? _widths[c - 32] : 556;
    }
    return total * size / 1000;
  }

  Uint8List save({required String title}) {
    final out = BytesBuilder();
    final offsets = <int>[];
    void put(String s) => out.add([for (final c in s.codeUnits) c & 0xFF]);
    void object(String body) {
      offsets.add(out.length);
      put('${offsets.length} 0 obj\n$body\nendobj\n');
    }

    put('%PDF-1.4\n');
    // Objects 1 to 5, then a page and its content for each page.
    object('<< /Type /Catalog /Pages 2 0 R >>');
    object('<< /Type /Pages /Count ${_pages.length} /Kids '
        '[${[for (var i = 0; i < _pages.length; i++) '${6 + i * 2} 0 R'].join(' ')}] >>');
    for (final font in const ['Helvetica', 'Helvetica-Bold']) {
      object('<< /Type /Font /Subtype /Type1 /BaseFont /$font /Encoding /WinAnsiEncoding >>');
    }
    object('<< /Title (${_escape(title)}) /Producer (FlowAtlas) >>');
    for (var i = 0; i < _pages.length; i++) {
      final content = _pages[i].toString();
      object('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${_n(width)} ${_n(height)}] '
          '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${7 + i * 2} 0 R >>');
      object('<< /Length ${content.length} >>\nstream\n${content}endstream');
    }
    final start = out.length;
    put('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
    for (final o in offsets) {
      put('${'$o'.padLeft(10, '0')} 00000 n \n');
    }
    put('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R /Info 5 0 R >>\nstartxref\n$start\n%%EOF\n');
    return out.toBytes();
  }

  static String _n(double v) => v.toStringAsFixed(2);

  static String _rgb(int c) =>
      [c >> 16 & 0xFF, c >> 8 & 0xFF, c & 0xFF].map((v) => (v / 255).toStringAsFixed(3)).join(' ');

  static String _escape(String s) =>
      String.fromCharCodes(_bytes(s)).replaceAllMapped(RegExp(r'[\\()]'), (m) => '\\${m[0]}');

  /// Characters outside the font's encoding are swapped for the nearest thing.
  static List<int> _bytes(String s) => [
        for (final c in s.replaceAll('→', 'to').replaceAll('₂', '2').replaceAll('−', '-').runes)
          switch (c) {
            0x2013 => 0x96,
            0x2014 => 0x97,
            0x2018 => 0x91,
            0x2019 => 0x92,
            0x2060 => 0x20,
            > 0xFF => 0x3F,
            _ => c,
          },
      ];

  /// Helvetica character widths, space to tilde.
  static const _widths = [
    278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, //
    556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, //
    1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778, //
    667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556, //
    333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, //
    556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584, //
  ];
}
