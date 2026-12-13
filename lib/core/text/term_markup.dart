library;

/// Underlined words with an explanation in the prototype markup
/// (docs/specs/item_tip_blocks.md § 1.5). Pure Dart: `ProtoText` draws
/// them.

/// [markup] escaped for a `tip="…"` attribute.
String protoTermAttr(String markup) => markup
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// `<term tip="…">[word]</term>`: [word] underlined; hovering it shows
/// [tipMarkup].
String protoTerm(String word, String tipMarkup) =>
    '<term tip="${protoTermAttr(tipMarkup)}">$word</term>';
