// Copyright 2014 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

/// Generates a self-contained, lossless HTML artifact for inline Antigravity
/// `<agent-embed>` rendering of Flutter widget preview PNG snapshots.
///
/// Usage:
///   `dart scripts/build_preview_embed.dart [manifest.json]`
///
/// If no file argument is provided, reads the JSON manifest from stdin.
///
/// Manifest schema:
/// ```json
/// {
///   "output": "/path/to/artifacts/widget_previews.html",
///   "title": "Optional heading",
///   "layout": "auto",
///   "slides": [
///     {
///       "label": "Before",
///       "caption": "RenderFlex overflow at 360px width",
///       "meta": "Dark · 360x240",
///       "path": "/path/to/scratch/before.png"
///     }
///   ]
/// }
/// ```
library;

import 'dart:convert';
import 'dart:io';

const _syncPendingMarker = '<!-- sync:pending -->';
const _tailwindScriptUrl = 'https://www.gstatic.com/antigravity/web/dev/tailwindcss.min.js';
const _layoutAuto = 'auto';
const _layoutSideBySide = 'side_by_side';
const _layoutTabs = 'tabs';
const _maxSideBySideSlides = 2;
const _defaultImageMime = 'image/png';
const _jpegImageMime = 'image/jpeg';
const _webpImageMime = 'image/webp';
const _keyOutput = 'output';
const _keyTitle = 'title';
const _keyLayout = 'layout';
const _keySlides = 'slides';
const _keyLabel = 'label';
const _keyCaption = 'caption';
const _keyMeta = 'meta';
const _keyPath = 'path';

final class _Slide {
  const _Slide({required this.dataUri, required this.label, this.caption, this.meta});

  final String label;
  final String? caption;
  final String? meta;
  final String dataUri;
}

Future<void> main(List<String> args) async {
  if (args.length > 1) {
    stderr.writeln('Usage: dart build_preview_embed.dart [manifest.json] (or pipe JSON on stdin)');
    exitCode = 2;
    return;
  }

  final String rawJson = args.length == 1
      ? await File(args.first).readAsString()
      : await stdin.transform(utf8.decoder).join();

  final String trimmed = rawJson.trim();
  if (trimmed.isEmpty) {
    stderr.writeln('Error: Empty JSON manifest.');
    exitCode = 2;
    return;
  }

  final Object? decoded = jsonDecode(trimmed);
  if (decoded is! Map<Object?, Object?>) {
    stderr.writeln('Error: Manifest must be a JSON object.');
    exitCode = 2;
    return;
  }

  final Map<String, Object?> manifest = _toStringMap(decoded);
  final Object? outputPath = manifest[_keyOutput];
  if (outputPath is! String || outputPath.isEmpty) {
    stderr.writeln('Error: Manifest requires a non-empty "$_keyOutput" path.');
    exitCode = 2;
    return;
  }

  final Object? rawSlides = manifest[_keySlides];
  if (rawSlides is! List<Object?> || rawSlides.isEmpty) {
    stderr.writeln('Error: Manifest requires a non-empty "$_keySlides" array.');
    exitCode = 2;
    return;
  }

  final slides = <_Slide>[];
  for (final Object? entry in rawSlides) {
    if (entry is! Map<Object?, Object?>) {
      continue;
    }
    final Map<String, Object?> map = _toStringMap(entry);
    final Object? imagePath = map[_keyPath];
    if (imagePath is! String || imagePath.isEmpty) {
      stderr.writeln('Error: Each slide requires a non-empty "$_keyPath".');
      exitCode = 2;
      return;
    }
    final imageFile = File(imagePath);
    if (!imageFile.existsSync()) {
      stderr.writeln('Error: Image file not found: $imagePath');
      exitCode = 2;
      return;
    }
    final List<int> bytes = await imageFile.readAsBytes();
    final String mime = _mimeTypeForPath(imagePath);
    final dataUri = 'data:$mime;base64,${base64Encode(bytes)}';
    final String label = map[_keyLabel] is String && (map[_keyLabel]! as String).isNotEmpty
        ? map[_keyLabel]! as String
        : _basename(imagePath);
    final String? caption = map[_keyCaption] is String ? map[_keyCaption]! as String : null;
    final String? meta = map[_keyMeta] is String ? map[_keyMeta]! as String : null;
    slides.add(_Slide(dataUri: dataUri, label: label, caption: caption, meta: meta));
  }

  if (slides.isEmpty) {
    stderr.writeln('Error: No valid slides found in manifest.');
    exitCode = 2;
    return;
  }

  final String? title = manifest[_keyTitle] is String ? manifest[_keyTitle]! as String : null;
  final String requestedLayout = manifest[_keyLayout] is String
      ? manifest[_keyLayout]! as String
      : _layoutAuto;
  final String layout = switch (requestedLayout) {
    _layoutSideBySide => _layoutSideBySide,
    _layoutTabs => _layoutTabs,
    _ => slides.length <= _maxSideBySideSlides ? _layoutSideBySide : _layoutTabs,
  };

  final String html = layout == _layoutTabs && slides.length > 1
      ? _renderTabsHtml(slides: slides, title: title)
      : _renderGridHtml(slides: slides, title: title);

  final outFile = File(outputPath);
  outFile.parent.createSync(recursive: true);
  await outFile.writeAsString(html);
  stdout.writeln(
    'Wrote $outputPath (${html.length} bytes, ${slides.length} slide(s), layout=$layout)',
  );
}

String _renderGridHtml({required List<_Slide> slides, String? title}) {
  final gridClass = slides.length == 1
      ? 'grid grid-cols-1 gap-2.5'
      : 'grid grid-cols-1 sm:grid-cols-2 gap-2.5';
  final headerHtml = title != null && title.isNotEmpty
      ? '<div class="text-xs font-semibold text-[var(--foreground)] pb-1.5 border-b border-[var(--card-border)]">${_escapeHtml(title)}</div>'
      : '';
  final String cardsHtml = slides.map(_renderGridCard).join('\n');

  return '''
$_syncPendingMarker
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <script src="$_tailwindScriptUrl"></script>
</head>
<body class="bg-transparent text-[var(--foreground)] antialiased p-0 m-0">
  <div class="py-2 space-y-2.5 min-w-0">
    $headerHtml
    <div class="$gridClass">
      $cardsHtml
    </div>
  </div>
</body>
</html>
''';
}

String _renderGridCard(_Slide slide) {
  final metaHtml = slide.meta != null && slide.meta!.isNotEmpty
      ? '<span class="font-mono text-[11px] text-[var(--muted-foreground)] shrink-0">${_escapeHtml(slide.meta!)}</span>'
      : '';
  final captionHtml = slide.caption != null && slide.caption!.isNotEmpty
      ? '<figcaption class="text-xs italic text-[var(--muted-foreground)] text-center">${_escapeHtml(slide.caption!)}</figcaption>'
      : '';

  return '''
<figure class="m-0 p-2.5 rounded-lg border border-[var(--card-border)] bg-[var(--card)] space-y-2 min-w-0">
  <div class="flex items-center justify-between gap-2 text-xs min-w-0">
    <span class="font-medium text-[var(--foreground)] truncate">${_escapeHtml(slide.label)}</span>
    $metaHtml
  </div>
  <div class="flex justify-center rounded-md overflow-hidden border border-[var(--card-border)] bg-[var(--background)] p-1.5">
    <img src="${slide.dataUri}" alt="${_escapeHtml(slide.label)}" class="max-w-full max-h-[320px] w-auto h-auto object-contain rounded" />
  </div>
  $captionHtml
</figure>''';
}

String _renderTabsHtml({required List<_Slide> slides, String? title}) {
  final titleHtml = title != null && title.isNotEmpty
      ? '<span class="text-xs font-semibold text-[var(--foreground)] shrink-0">${_escapeHtml(title)}</span>'
      : '';
  final String buttonsHtml = <String>[
    for (var i = 0; i < slides.length; i++)
      '<button type="button" data-idx="$i" class="tab-btn px-2.5 py-1 rounded-md text-xs font-medium border border-[var(--card-border)] cursor-pointer">${_escapeHtml(slides[i].label)}</button>',
  ].join('\n        ');

  final String slidesJson = jsonEncode(<Map<String, Object?>>[
    for (final s in slides)
      <String, Object?>{
        'label': s.label,
        'caption': s.caption ?? '',
        'meta': s.meta ?? '',
        'src': s.dataUri,
      },
  ]).replaceAll('</', r'<\/');

  return '''
$_syncPendingMarker
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <script src="$_tailwindScriptUrl"></script>
</head>
<body class="bg-transparent text-[var(--foreground)] antialiased p-0 m-0">
  <div class="py-2 space-y-2.5 min-w-0">
    <div class="flex flex-wrap items-center justify-between gap-2 pb-1.5 border-b border-[var(--card-border)]">
      $titleHtml
      <div class="flex flex-wrap gap-1.5" id="tabs">
        $buttonsHtml
      </div>
    </div>
    <div class="space-y-1.5">
      <div class="flex justify-center rounded-lg overflow-hidden border border-[var(--card-border)] bg-[var(--card)] p-2">
        <img id="preview-img" class="max-w-full max-h-[320px] w-auto h-auto object-contain rounded" alt="Widget preview" />
      </div>
      <div class="flex items-center justify-between gap-2 text-xs text-[var(--muted-foreground)]">
        <span id="preview-caption" class="italic"></span>
        <span id="preview-meta" class="font-mono shrink-0"></span>
      </div>
    </div>
  </div>
  <script>
    const slides = $slidesJson;
    const img = document.getElementById('preview-img');
    const cap = document.getElementById('preview-caption');
    const meta = document.getElementById('preview-meta');
    const btns = Array.from(document.querySelectorAll('.tab-btn'));
    function show(idx) {
      const s = slides[idx];
      img.src = s.src;
      img.alt = s.label;
      cap.textContent = s.caption;
      meta.textContent = s.meta;
      btns.forEach((b, i) => {
        if (i === idx) {
          b.style.background = 'var(--primary)';
          b.style.color = 'var(--primary-foreground)';
          b.style.borderColor = 'var(--primary)';
        } else {
          b.style.background = 'transparent';
          b.style.color = 'var(--foreground)';
          b.style.borderColor = 'var(--card-border)';
        }
      });
    }
    btns.forEach((b) => b.addEventListener('click', () => show(Number(b.dataset.idx))));
    show(0);
  </script>
</body>
</html>
''';
}

String _mimeTypeForPath(String path) {
  final String lower = path.toLowerCase();
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
    return _jpegImageMime;
  }
  if (lower.endsWith('.webp')) {
    return _webpImageMime;
  }
  return _defaultImageMime;
}

String _basename(String path) {
  final String normalized = path.replaceAll(r'\', '/');
  final int idx = normalized.lastIndexOf('/');
  return idx >= 0 ? normalized.substring(idx + 1) : normalized;
}

String _escapeHtml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

Map<String, Object?> _toStringMap(Map<Object?, Object?> raw) => <String, Object?>{
  for (final MapEntry(:key, :value) in raw.entries)
    if (key is String) key: value,
};
