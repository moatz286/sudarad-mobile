/// Voice commands for report dictation.
///
/// Speech engines return plain words, so saying "no focal lesion full stop"
/// yields the literal text "no focal lesion full stop". [DictationCommands.format]
/// turns the spoken command words into punctuation / line breaks and tidies
/// the spacing.
///
/// It is applied to the *raw* transcript whenever it is displayed or inserted
/// (never stored back), so it is safe to call repeatedly and a language switch
/// re-formats the same raw text.
///
/// Deliberately NOT supported: "period" and "colon" — both are ordinary words
/// in reports ("neonatal period", "the colon is distended") and would be
/// corrupted. (Arabic "نقطتان" for ":" is safe: the anatomical word is "القولون".)
///
/// Mirrors `src/utils/dictationCommands.ts` in the web app; keep the two
/// command tables in sync.
class DictationCommands {
  DictationCommands._();

  static final List<_Matcher> _en = _build(const [
    _Command(['new paragraph', 'next paragraph'], '\n\n'),
    _Command(['new line', 'next line'], '\n'),
    _Command(['full stop'], '.'),
    _Command(['comma'], ','),
    _Command(['semicolon', 'semi colon'], ';'),
    _Command(['question mark'], '?'),
    _Command(['exclamation mark'], '!'),
  ]);

  static final List<_Matcher> _ar = _build(const [
    _Command(['فقرة جديدة'], '\n\n'),
    _Command(['سطر جديد'], '\n'),
    _Command(['فاصلة منقوطة'], '؛'),
    _Command(['فاصلة'], '،'),
    _Command(['علامة استفهام'], '؟'),
    _Command(['علامة تعجب'], '!'),
    _Command(['نقطتان'], ':'),
    _Command(['نقطة'], '.'),
  ]);

  // A command only counts as a whole word (letters, combining marks such as
  // Arabic diacritics, and digits all count as part of a word).
  static List<_Matcher> _build(List<_Command> commands) {
    final flat = <_Matcher>[];
    for (final c in commands) {
      for (final phrase in c.phrases) {
        final body = phrase.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s+');
        flat.add(_Matcher(
          phrase.length,
          RegExp(
            r'(?<![\p{L}\p{M}\p{N}])' + body + r'(?![\p{L}\p{M}\p{N}])',
            unicode: true,
            caseSensitive: false,
          ),
          c.output,
        ));
      }
    }
    // Longest phrase first so "فاصلة منقوطة" wins over "فاصلة".
    flat.sort((a, b) => b.length.compareTo(a.length));
    return flat;
  }

  static final RegExp _spaceBeforePunctuation = RegExp(r'[ \t]+(?=[.,:;?!،؛؟\n])');
  static final RegExp _indentAfterNewline = RegExp(r'\n[ \t]+');
  static final RegExp _repeatedSpaces = RegExp(r'[ \t]{2,}');
  static final RegExp _sentenceStart = RegExp(r'(^|[.?!]\s+|\n)(\p{Ll})', unicode: true);

  /// Replaces spoken commands with punctuation/line breaks and tidies spacing.
  /// [localeId] is the speech locale (`ar_SA` → Arabic commands, anything else
  /// → English commands, which also capitalise sentence starts).
  static String format(String raw, String localeId) {
    if (raw.isEmpty) return '';
    final arabic = localeId.toLowerCase().startsWith('ar');
    var text = raw;
    for (final m in arabic ? _ar : _en) {
      text = text.replaceAll(m.regex, m.output);
    }
    text = text
        .replaceAll(_spaceBeforePunctuation, '')
        .replaceAll(_indentAfterNewline, '\n')
        .replaceAll(_repeatedSpaces, ' ')
        .trim();
    if (!arabic) {
      text = text.replaceAllMapped(
        _sentenceStart,
        (m) => '${m[1]}${m[2]!.toUpperCase()}',
      );
    }
    return text;
  }
}

class _Command {
  final List<String> phrases;
  final String output;
  const _Command(this.phrases, this.output);
}

class _Matcher {
  final int length;
  final RegExp regex;
  final String output;
  const _Matcher(this.length, this.regex, this.output);
}
