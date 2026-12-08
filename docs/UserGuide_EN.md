# Vittix Indic Keyboard Layout File Guide

This guide explains how to create and edit keyboard layout JSON files used by the Vittix Indic Keyboard application.

## Where layout files go

Place layout files under:

```text
layouts\<group>\<layout-name>.json
```

Examples:

```text
layouts\devnagari\krutidev_010.json
layouts\gujarati\remington.json
layouts\custom\press_custom_1.json
```

At runtime, the keyboard app loads all `*.json` files under the configured layouts folder, including subfolders. The subfolder name becomes the layout `Group` shown in the app.

## Minimum valid layout file

Use this as a starting template:

```json
{
  "version": "1.0",
  "layout_id": "my-layout-id",
  "name": "My Layout",
  "script": "Devanagari",
  "encoding": "legacy",
  "font_family": "My Font",
  "layout_type": "standard",
  "properties": {},
  "direct": {},
  "prebase": {},
  "postbase": {},
  "modifiers": {},
  "sequences": {}
}
```

An empty file is invalid. The root JSON value must be an object.

## Top-level fields

### `layout_id`

Unique internal identifier for the layout.

Example:

```json
"layout_id": "krutidev-010"
```

### `name`

User-facing display name.

Example:

```json
"name": "KrutiDev Devanagari 010"
```

### `script`

The script/language family.

Shipped layouts currently use:

- `Devanagari`
- `Gujarati`

The editor can present additional script labels, but a label alone does not
mean a shipped or runtime-verified layout exists for that script.

### `version`

The supported layout schema version is `1.0`.

- A missing `version` is treated as legacy-compatible `1.0`.
- An explicit `"1.0"` is supported.
- An empty or unsupported declared version is a validation error.

### `encoding`

Describes the font/output style.

Common values:

- `legacy`
- `unicode`

The encoding also decides the output order of the pre-base matra and the
reph (see [Typewriter typing order](#typewriter-typing-order-unicode-layouts)):
`legacy` layouts emit in visual (font) order; `unicode` layouts reorder to
Unicode's logical order. A missing encoding behaves as `legacy`.

### `font_family`

The font name expected for preview/output.

Examples:

- `Kruti Dev 010`
- `Gopika`
- `SHREE-GUJ-0708`

### `layout_type`

Free-form classification string.

Examples:

- `standard`
- `remington`
- `phonetic`
- `custom`

### `properties`

Optional key-value metadata. Values must be scalar JSON values, typically strings.

Current known keys:

- `HotkeySwitch`
- `HotkeyAction`

Example:

```json
"properties": {
  "HotkeySwitch": "Ctrl+Alt+K",
  "HotkeyAction": "Toggle"
}
```

## Mapping sections

### `direct`

Maps a typed key directly to output text.

Format:

```json
"direct": {
  "a": "v",
  "k": "d",
  "h": "g"
}
```

Notes:

- Keys are case-sensitive.
- Values are strings.
- Use this for simple one-key mappings.

### `prebase`

Used for characters that should be handled before the base consonant or that need special composition behavior.

Format:

```json
"prebase": {
  "f": {
    "key": "f",
    "glyph": "િ",
    "map_type": "i-matra",
    "metadata": {}
  }
}
```

Accepted fields inside each entry:

- `key`: physical input key
- `glyph`: output glyph
- `map_type`: preferred field name
- `type`: legacy alias also accepted by the loader
- `metadata`: optional object with extra string values

Notes:

- The JSON object key and the inner `key` value should normally match.
- Older layout files in this repo often use `type` instead of `map_type`.
- If both are missing, the loader defaults to `prebase`.

### `postbase`

Maps keys to post-base vowel signs or similar output that comes after the base letter.

Format:

```json
"postbase": {
  "A": "ા",
  "i": "િ",
  "o": "ો"
}
```

### `modifiers`

Defines modifier records. The current runtime executes only the `halant` and
`reph` rules; other modifier records are retained for compatibility and shown
as validation warnings.

Format:

```json
"modifiers": {
  "halant": {
    "key": "\\",
    "glyph": "્",
    "map_type": "join_next",
    "metadata": {}
  },
  "reph": {
    "key": "Z",
    "glyph": "ર્",
    "map_type": "move_to_cluster_start",
    "metadata": {}
  }
}
```

Accepted fields inside each entry:

- `key`
- `glyph`
- `map_type`: preferred field name
- `behavior`: legacy alias also accepted by the loader
- `metadata`

Notes:

- Existing layouts often use `behavior` instead of `map_type`.
- If both are missing, the loader defaults to `modifier`.
- The reph rule is found by its `move_to_cluster_start` behavior (or, if no
  rule carries that tag, by the rule name `reph`). Declare the reph as this
  rule, not as a plain `postbase` string: a postbase string is emitted where
  it is typed and is never reordered.

### Typewriter typing order (Unicode layouts)

Typewriter layouts (Remington, KrutiDev-style) are typed in **visual** order:
the i-matra key (ि / િ) is pressed **before** its consonant, and the reph key
is pressed **after** the syllable it sits on. Unicode stores text in
**logical** order (कि is क + ि; र्म is र + ् + म), so for layouts with
`"encoding": "unicode"` the engine reorders:

| Typed (Hindi Remington GAIL) | Result |
|---|---|
| `f` `d` (ि, क) | कि |
| `f` `L` `F` (ि, स्, थ) | स्थि: the matra waits through half-forms |
| `f` `d` `+` (ि, क, ्र) | क्रि: the matra moves behind ्र or a nukta |
| `f` `d` `` ` `` `'` (ि, क, halant, ष) | क्षि: after a halant the matra waits for the next consonant |
| `d` `e` `Z` (क, म, reph) | कर्म: the reph moves to the start of the last syllable |
| `e` `A` `Z` (म, ा, reph) | र्मा: matras and signs stay inside the syllable |
| `Z` `e` (reph, म) | र्म: a reph typed first waits for the next consonant |

How it works:

- A pre-base matra key (a `prebase` entry) stays pending until the next full
  consonant and is typed right after it. With no consonant (for example a
  space or digit next) it is committed before that key, as typed.
- The reph rule moves to the start of the syllable typed just before it: the
  engine deletes that syllable with Backspace and retypes it behind the reph.
  If no syllable is open (start of a word, after a space or a cursor move),
  the reph waits for the next consonant instead.
- Backspace deletes in logical order: after कि it removes ि first.
- Characters are recognised by their Unicode block positions (consonants,
  virama, nukta, vowel signs), so the rules hold for every Indic script.

`legacy` layouts are not reordered: their fonts expect visual order.

### `sequences` (Deprecated)

Defines multi-key combinations.

**Note:** Multi-key sequences are currently not executed by the runtime to avoid delayed prefix matching on the critical input path. This section is temporarily tolerated in existing JSON files for backward compatibility, but the editor and validator will display a deprecation warning.

Do not use sequences for new layouts. Instead, use halant-based conjunct entry (e.g., typing the first consonant, the halant key, and the second consonant).

## Complete example

```json
{
  "layout_id": "sample-gujarati-layout",
  "name": "Sample Gujarati Layout",
  "script": "Gujarati",
  "encoding": "unicode",
  "font_family": "Shruti",
  "layout_type": "phonetic",
  "properties": {
    "HotkeySwitch": "Ctrl+Alt+K",
    "HotkeyAction": "Toggle"
  },
  "direct": {
    "k": "ક",
    "g": "ગ",
    "a": "અ"
  },
  "prebase": {
    "f": {
      "key": "f",
      "glyph": "િ",
      "map_type": "i-matra",
      "metadata": {}
    }
  },
  "postbase": {
    "A": "ા",
    "i": "િ",
    "o": "ો"
  },
  "modifiers": {
    "halant": {
      "key": "\\",
      "glyph": "્",
      "map_type": "join_next",
      "metadata": {}
    },
    "reph": {
      "key": "Z",
      "glyph": "ર્",
      "map_type": "move_to_cluster_start",
      "metadata": {}
    }
  }
}
```

## Creating a new layout

1. Copy an existing layout file that is close to what you need.
2. Change `layout_id`, `name`, `font_family`, and `layout_type`.
3. Update the `direct` map first so basic typing works.
4. Add `prebase` and `postbase` mappings for vowel signs and matras.
5. Add executable `halant` and/or `reph` modifier rules when needed. Use a
   halant key to produce conjuncts.
6. Save the file as UTF-8 JSON.
8. Place it under the correct `layouts\<group>\` folder.
9. Restart the keyboard app or rebuild/copy the layout into the output folder if you are testing from `build\Win32`.

## Using the Layout Editor

The Layout Editor can open any layout file, edit supported mapping fields, save
to the selected file, and run the shared validator. It preserves mapping
`map_type` and metadata that its grids do not expose; the saved file still
follows the same JSON format described above.

Editor fields map roughly as follows:

- Layout name box -> `name`
- Font selection -> `font_family`
- Script selection -> `script`
- Properties grid -> `properties`
- Direct grid -> `direct`
- Prebase grid -> `prebase`
- Postbase grid -> `postbase`
- Modifiers grid -> `modifiers`
- Sequences grid -> `sequences` (Read-only, deprecated)
- Hotkey fields -> `properties.HotkeySwitch` and `properties.HotkeyAction`

### Gujarati character helper

The **Keyboard** tab includes an offline character helper below the visual
keyboard. It contains all 91 assigned characters from the Gujarati Unicode
block (Unicode 18.0.0), grouped into vowels, consonants, matras, signs, digits,
and extended characters. Unassigned code points are omitted.

1. Open a Gujarati layout with `encoding: "unicode"`, or choose **New**.
   New layouts start as Gujarati Unicode with a generated layout ID and
   Nirmala UI as the font; enter a layout name before saving.
2. Click a printable key on the visual keyboard. Click its Shift key to
   switch views, then select the shifted key to edit that mapping.
3. Search by character, name, alias such as `halant`, or code point such as
   `U+0A95`. Choose a category to narrow the palette.
4. **Select a character tile, then double-click its destination keyboard key
   to assign it.** Alternatively, select a key first and double-click the
   character tile. Both gestures use the same replacement notice and undo
   behavior as the Assign button. Without a selected key, double-clicking a
   character tile only previews it.
   To compose an output first, select a tile and click **Use character**.
   **Append character** adds the selected character to the output instead.
5. To build `ક્`, choose `ક` and click **Add halant / remove inherent vowel**.
   To build `ક્ષ`, then select `ષ` and click **Append character**. The
   Unicode sequence is shown beneath the output preview.
6. Click **Assign direct output to ...**. Replacing an existing Direct
   mapping shows its old and new output before confirmation. Each helper
   assignment can be undone and redone separately.

Tiles marked `*` have assignments in Direct, Prebase, Postbase, or executable
Modifiers. **Unassigned only** filters those tiles out; composed outputs such
as `ક્` have their own assignment status in the composer. Deprecated `sequences`
do not count toward assignment coverage.

The dotted circle used to display combining marks is a visual aid: selecting
`◌િ` stores only `િ`. Half-forms and conjuncts are stored as Unicode character
sequences; their appearance depends on the font and surrounding text.

This version assigns **Direct outputs**. Keys already used by Prebase,
Postbase, or Modifiers are protected: edit their behavior in the corresponding
mapping tab or choose another key. The helper does not turn a character into
a contextual typing rule. Legacy font encodings and other scripts continue
to use the existing mapping grids.

## Rules and limitations

- The root JSON must be an object.
- Top-level section names are case-sensitive.
- Scalar map values must be strings, numbers, booleans, or null. Objects and arrays are not accepted where a plain value is expected.
- Duplicate keys in the same JSON object are invalid and may load unpredictably.
- Empty files will fail to load.
- Invalid JSON in one file can prevent that layout from loading.
- The app scans every `*.json` file in the layouts folder tree, so do not keep broken scratch files there.
- Cross-map overlap diagnostics are available to validation callers but remain
  opt-in because legacy shipped layouts intentionally overlap some maps.

## Troubleshooting

### Error: `Layout file is empty`

The file exists but contains no JSON. Replace it with a valid object.

### Error: `Layout file does not contain a valid JSON object`

The file contains invalid JSON or the root is not a JSON object.

### Error about scalar value/object

A field like `direct`, `postbase`, `sequences`, or `properties` contains an object/array where a plain value was expected.

Bad:

```json
"direct": {
  "k": { "glyph": "ક" }
}
```

Good:

```json
"direct": {
  "k": "ક"
}
```

## Recommended workflow

For fastest results:

1. Start from an existing layout in the same script.
2. Edit only a few keys at a time.
3. Keep the file in UTF-8.
4. Test after each small change.

## Reference files in this repo

Useful examples:

- [layouts/devnagari/krutidev_010.json](d:/ketan/github/vittix-indic-keyboard/layouts/devnagari/krutidev_010.json)
- [layouts/devnagari/shreelipi_0708.json](d:/ketan/github/vittix-indic-keyboard/layouts/devnagari/shreelipi_0708.json)
- [layouts/gujarati/remington.json](d:/ketan/github/vittix-indic-keyboard/layouts/gujarati/remington.json)
- [Keyboard/Layout/LayoutLoader.pas](d:/ketan/github/vittix-indic-keyboard/Keyboard/Layout/LayoutLoader.pas)
- [Shared/LayoutJson.pas](../Shared/LayoutJson.pas)
- [LayoutEditor/Forms/frmEditorMain.pas](../LayoutEditor/Forms/frmEditorMain.pas)
