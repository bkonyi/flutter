---
name: flutter-add-widget-preview
description: "Visually verify, snapshot, and live-preview Flutter UI with @Preview and the headless widget-preview CLI (list, snapshot, stop, /live). Use whenever adding or modifying any Flutter widget, screen, form, theme, or visual state (including full-stack features touching Flutter UI), debugging layout/overflow bugs, or sharing inline before/after UI screenshots."
metadata:
  last_modified: Sat, 12 Dec 2026 00:00:00 GMT
---
# Previewing Flutter Widgets

## Contents
- [When to Use Widget Previews](#when-to-use-widget-previews)
- [Permanent vs. Temporary Previews](#permanent-vs-temporary-previews)
- [Headless Visual Iteration & Debugging Workflow (CLI)](#headless-visual-iteration--debugging-workflow-cli)
- [Sharing Screenshots Inline in Conversation](#sharing-screenshots-inline-in-conversation)
- [Interactive /live Viewer & Embed Mode](#interactive-live-viewer--embed-mode)
- [Authoring Previews](#authoring-previews)
- [Handling Limitations](#handling-limitations)
- [Examples](#examples)

## When to Use Widget Previews

Treat headless widget previews as a default verification step whenever adding or modifying Flutter UI (screens, widgets, forms, cards, dialogs, themes, or visual states), including full-stack or multi-package features that touch Flutter UI. Static analysis and widget tests do not catch visual defects; inspect rendered snapshots and structured diagnostics directly instead of guessing from source code or booting the entire app, and embed key snapshots inline in your final response.

## Permanent vs. Temporary Previews

Keep the repository clean by deciding upfront whether a `@Preview` belongs in version control:

- **Keep permanent previews** when the user asks to add or update previews, or when the project already maintains a preview suite (discovered via `flutter widget-preview list`) and the new preview covers a reusable component or lasting UI state matching the project's conventions.
- **Remove temporary previews** when you add an ad-hoc `@Preview` function or file solely to visually verify a one-off edit, bug fix, or transient state in a repo without an existing preview suite (or where permanent coverage was not requested). Capture and visually inspect the PNG snapshots first, then delete the temporary `@Preview` code and re-run `flutter analyze` and `git status` so no throwaway preview code remains in the diff.
- **Keep artifacts out of the repo**: Always save snapshot PNGs outside the git working tree (for example, in the conversation artifact or scratch directory).

## Headless Visual Iteration & Debugging Workflow (CLI)

Use the headless CLI subcommands to discover previews, capture off-screen PNGs with runtime diagnostics, and manage the warm per-project preview daemon:

- **Discover previews (`list`)**:
  `flutter widget-preview list [--file <path-or-package-uri>] [--machine] [--no-sync]`
  Uses the analysis server without launching Chrome when no preview session is active. Lists canonical preview IDs, groups, names, configured sizes, and compile error status.
- **Capture snapshot and diagnostics (`snapshot`)**:
  `flutter widget-preview snapshot <preview-id-or-name> -o <path.png> [options]`
  Renders an off-screen PNG and collects structured build, layout, paint, and `RenderFlex` overflow diagnostics. Exits non-zero when `hasErrors` is true. Pass the exact canonical ID returned by `list` (`MultiPreview` targets include `#0`, `#1`, etc. suffixes).
  Key options:
  - `--width <px>`, `--height <px>`: Override viewport size in logical pixels.
  - `--brightness light|dark`: Override theme brightness.
  - `--text-scale-factor <num>`: Override text scale factor.
  - `--pixel-ratio <num>`: Override device pixel ratio.
  - `--pump-ms <0-2000>`: Optional settle delay in milliseconds before capture.
  - `-o, --output <path>`: Write the rendered PNG to a file path.
  - `--machine`: Emit JSON diagnostics and metadata (`--no-image` omits base64 image bytes from JSON).
  - `--[no-]sync`: Synchronize on-disk edits and reload before capturing (defaults to on).
  - `--[no-]daemon`: Reuse or start a warm per-project headless daemon recorded in `.widget_preview/session.json` (15-minute idle timeout; defaults to on locally, off on CI).
  - `--dtd-url <uri>`: Target an existing Dart Tooling Daemon instance.
- **Stop daemon (`stop`)**:
  `flutter widget-preview stop`
  Stops the running warm per-project headless daemon.

> Headless runs automatically exclude `.widget_preview/` in `.git/info/exclude` without modifying tracked `.gitignore` files.

### Agent Iteration Checklist

1. Discover existing previews with `flutter widget-preview list` (or `--file <path>`). If the modified widget or new UI state lacks a preview, add a focused `@Preview` or `MultiPreview` following the [Permanent vs. Temporary Previews](#permanent-vs-temporary-previews) rule.
2. Before editing code for a UI or layout fix, capture a baseline **before** snapshot saved outside the git working tree (for example, in the conversation artifact or scratch directory).
3. Inspect the saved PNG with `read_file` alongside any structured diagnostics (`--machine` or stderr) to pinpoint overflows, clipping, contrast, or spacing bugs.
4. Edit the widget and capture an **after** snapshot. The warm daemon automatically syncs edits (`--sync`) and hot-reloads (falling back to hot restart when needed).
5. Verify relevant variants (`--brightness light` vs `dark`, narrow/wide `--width`/`--height`, `--text-scale-factor`) until `hasErrors` is false and every rendered PNG passes visual inspection.
6. Run `flutter widget-preview stop` when finished. If you added a temporary `@Preview` solely for verification, delete it and confirm a clean diff with `flutter analyze` and `git status`.
7. Share the verified snapshot(s) inline in your final response following [Sharing Screenshots Inline in Conversation](#sharing-screenshots-inline-in-conversation).

## Sharing Screenshots Inline in Conversation

Always keep snapshot PNGs outside the git working tree (in the conversation artifact or scratch directory).

### In Antigravity (Desktop & Mobile)

Raw markdown `![...](C:/...)` paths written by CLI commands do not sync to mobile Antigravity. Instead, bundle the lossless PNGs into a self-contained HTML artifact using the skill's zero-dependency Dart helper (`scripts/build_preview_embed.dart`), sync it with a 1-line `edit_file` (`ArtifactMetadata`), and embed it with `<agent-embed>`:

1. Pipe a JSON manifest to `dart <skill-dir>/scripts/build_preview_embed.dart` (or pass a scratch `.json` file path as the single argument):

```json
{
  "output": "<artifacts-dir>/widget_previews.html",
  "title": "Before vs After",
  "layout": "auto",
  "slides": [
    {
      "label": "Before",
      "caption": "RenderFlex overflow at 360px width",
      "meta": "Dark · 360x240",
      "path": "<artifacts-dir>/scratch/before.png"
    },
    {
      "label": "After",
      "caption": "Wrapped text with ellipsis, zero overflow",
      "meta": "Dark · 360x240",
      "path": "<artifacts-dir>/scratch/after.png"
    }
  ]
}
```

   - `layout` supports `"auto"` (default: 1-2 slides side-by-side, 3+ slides tabbed), `"side_by_side"`, or `"tabs"`.
   - The script writes lossless `data:image/png;base64,...` HTML with `<!-- sync:pending -->` on line 1 (zero base64 tokens emitted by the model).
2. Run a 1-line `edit_file` on `<artifacts-dir>/widget_previews.html` replacing `<!-- sync:pending -->` with `<!-- sync:ready -->` and setting `ArtifactMetadata` (`UserFacing: true`, `RequestFeedback: false`, plus a concise `Summary`) so Antigravity registers and syncs the artifact to both desktop and mobile.
3. Include the embed directly in your final response body (never buried inside a tool call):

```html
<agent-embed src="file:///<artifacts-dir>/widget_previews.html"></agent-embed>
```

### Other Hosts (Markdown Fallback)

When `<agent-embed>` is not available, embed verified snapshot PNGs inline using standard markdown image syntax pointing to the saved absolute path (using forward slashes on Windows). For before/after, Light vs Dark, or Mobile vs Desktop comparisons, place the images in a centered markdown table with a subtitle row directly beneath:

```markdown
| Before | After |
| :---: | :---: |
| ![Before](C:/path/to/artifacts/scratch/before.png) | ![After](C:/path/to/artifacts/scratch/after.png) |
| *RenderFlex overflow at 360px width* | *Wrapped text with ellipsis, zero overflow* |
```

## Interactive `/live` Viewer & Embed Mode

Running `flutter widget-preview start` (or `--headless` / `--web-server`) serves a DWDS-free interactive `/live` viewer and chromeless `/?embed=1` view at `webPreviewUri` (recorded in `.widget_preview/session.json` and `--machine` startup output).

The `/live` toolbar includes:
- Preview selector (single preview or grouped all-previews gallery)
- Brightness toggle and **Light + Dark** side-by-side split view
- Viewport presets, custom `W x H` inputs, and drag-to-resize frame handles
- Canvas zoom controls (`0.25` to `4.0`)
- Render-box **bounds and overflow overlay**
- Canonical preview ID copy button and live `Reload` button

Supported URL fragment parameters:
- `previewId`: Canonical preview ID, shorthand name, or `*` (or omitted) for gallery
- `brightness`: `light` or `dark`
- `width`, `height`: Explicit viewport dimensions in logical pixels
- `textScale`: Explicit text scale factor
- `zoom`: Canvas zoom multiplier (`0.25` to `4.0`)

Example `/live` URL:
`http://localhost:<port>/live#previewId=<id>&brightness=dark&width=390&height=844`

Share the `/live` URL with the user for interactive review, or open it in a browser tool when testing interactive gestures such as scrolling, tapping, or dragging.

## Authoring Previews

### Preview Guidelines

- **Target Elements:** Apply `@Preview` to top-level functions, static methods within a class, or public widget constructors/factories that have no required arguments and return a `Widget` or `WidgetBuilder`.
- **Imports:** Always import `package:flutter/widget_previews.dart` to access preview annotations.
- **Custom Annotations:** Extend `Preview` to inject common properties (themes, wrappers, sizes) across multiple widgets.
- **Multiple Configurations:** Apply multiple `@Preview` annotations to one target, or extend `MultiPreview` to encapsulate common multi-preview configurations.
- **Runtime Transformations:** Override `transform()` in custom `Preview` or `MultiPreview` classes to modify configurations dynamically at runtime.

### Preview Parameters

The `@Preview` annotation supports:
- `name`: Descriptive name for the preview instance.
- `group`: Group name for related previews.
- `size`: Artificial constraints using a `Size` object.
- `textScaleFactor`: Custom font scale factor.
- `wrapper`: Function wrapping the previewed widget in a parent widget tree.
- `theme`: Function returning a `PreviewThemeData` subclass instance with sequential theme layering.
- `brightness`: Initial `Brightness` (`Brightness.light` or `Brightness.dark`).
- `localizations`: Function applying a localization configuration.

## Handling Limitations

Because the Widget Previewer runs in a web environment:
- **No Native APIs:** Avoid native plugins or `dart:io` / `dart:ffi` imports (including transitive dependencies). Use conditional imports or preview wrappers to mock or bypass them.
- **Asset Paths:** Use package-based paths for assets loaded via `dart:ui` `fromAsset` APIs (for example, `packages/my_package_name/assets/my_image.png`).
- **Public Callbacks:** Ensure callback arguments passed to preview annotations are public and constant for code generation.
- **Constraints:** Provide explicit constraints via `size` in `@Preview` (or `--width`/`--height` in `snapshot`) when previewing unconstrained widgets.
- **Build Caching:** The previewer caches builds in `.widget_preview/` in the project root.

## Examples

### Basic Preview
```dart
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

@Preview(name: 'Submit Button', group: 'Form Controls')
Widget submitButtonPreview() => const ElevatedButton(
      onPressed: null,
      child: Text('Submit'),
    );
```

### Custom Preview with PreviewThemeData and Transformation
```dart
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

final class ThemedPreview extends Preview {
  const ThemedPreview({
    super.name,
    super.group,
    super.brightness,
  });

  PreviewThemeData _themeBuilder() =>
      CustomThemeData(brightness: brightness);

  @override
  Preview transform() {
    final originalPreview = super.transform();
    final themeVariant = switch (brightness) {
      null => 'Responsive',
      final b => b.name,
    };

    final builder = originalPreview.toBuilder();
    final baseName = originalPreview.name ?? 'Preview';
    builder
      ..name = '$baseName [$themeVariant]'
      ..theme = _themeBuilder;

    return builder.build();
  }
}

final class CustomThemeData extends PreviewThemeData {
  const CustomThemeData({this.brightness});

  final Brightness? brightness;

  @override
  Widget apply(BuildContext context, Widget child) {
    return Theme(
      data: ThemeData.from(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: brightness ??
              MediaQuery.maybePlatformBrightnessOf(context) ??
              Brightness.light,
        ),
      ),
      child: child,
    );
  }
}

@ThemedPreview(name: 'Themed Action Button', brightness: Brightness.dark)
Widget themedButtonPreview() => const ElevatedButton(
      onPressed: null,
      child: Text('Action'),
    );
```

### MultiPreview Implementation
```dart
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

/// Creates light and dark mode previews automatically.
final class MultiBrightnessPreview extends MultiPreview {
  const MultiBrightnessPreview({required this.name});

  final String name;

  @override
  List<Preview> get previews => const [
        Preview(brightness: Brightness.light),
        Preview(brightness: Brightness.dark),
      ];

  @override
  List<Preview> transform() {
    final previews = super.transform();
    return previews.map((preview) {
      final builder = preview.toBuilder()
        ..group = 'Brightness'
        ..name = '$name - ${preview.brightness!.name}';
      return builder.build();
    }).toList();
  }
}

@MultiBrightnessPreview(name: 'Primary Card')
Widget cardPreview() => const Card(
      child: Padding(
        padding: EdgeInsets.all(8.0),
        child: Text('Content'),
      ),
    );
```
