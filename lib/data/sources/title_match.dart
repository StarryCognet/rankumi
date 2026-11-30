import '../models/anime_ref.dart';

/// 标题归一化与跨源匹配。
///
/// Bangumi 的 name_cn 和 B 站标题经常只差季数、剧场版后缀、全半角或标点，
/// 这里做保守匹配：只接受高置信度结果，拿不准就交给用户手动关联。
class TitleMatcher {
  static String normalize(String input) {
    var text = input.toLowerCase();
    // 全角转半角
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      if (rune >= 0xFF01 && rune <= 0xFF5E) {
        buffer.writeCharCode(rune - 0xFEE0);
      } else if (rune == 0x3000) {
        buffer.write(' ');
      } else {
        buffer.writeCharCode(rune);
      }
    }
    text = buffer.toString();

    text = text.replaceAll(RegExp(r'<[^>]*>'), '');
    // 去掉括号内容：季数、年份、副标题常常在这里
    text = text.replaceAll(RegExp(r'[\(（\[【][^\)）\]】]*[\)）\]】]'), '');
    // 常见后缀
    text = text.replaceAll(
      RegExp(
        r'(第[一二三四五六七八九十0-9]+[季期部]|season\s*\d+|s\d+|'
        r'\d+(st|nd|rd|th)\s*season|剧场版|劇場版|movie|the movie|'
        r'tv版|tv|ova|ona|特别篇|特別篇|总集篇|總集篇|最终季|最終季)',
        caseSensitive: false,
      ),
      '',
    );
    // 标点与空白
    text = text.replaceAll(RegExp(r'''[\s\-_:：·・,，.。!！?？/\\|~～"“”'‘’]'''), '');
    return text;
  }

  static bool isLikelySame(String a, String b) {
    final na = normalize(a);
    final nb = normalize(b);
    if (na.isEmpty || nb.isEmpty) return false;
    if (na == nb) return true;
    if (na.length < 4 || nb.length < 4) return false;
    if (na.contains(nb) || nb.contains(na)) return true;
    // 去掉季数后仍然高度相似（长度差不超过 2，且短串是长串的前缀）
    final shorter = na.length <= nb.length ? na : nb;
    final longer = na.length <= nb.length ? nb : na;
    return longer.startsWith(shorter) && longer.length - shorter.length <= 2;
  }

  static AnimeRef? findMatch(AnimeRef target, Iterable<AnimeRef> candidates) {
    final targetTitles = [
      target.title,
      if (target.titleCn != null) target.titleCn!,
      ...target.aliases,
    ];
    AnimeRef? best;
    for (final candidate in candidates) {
      if (identical(candidate, target)) continue;
      final candidateTitles = [
        candidate.title,
        if (candidate.titleCn != null) candidate.titleCn!,
        ...candidate.aliases,
      ];
      for (final a in targetTitles) {
        for (final b in candidateTitles) {
          if (isLikelySame(a, b)) {
            // 已经有 Bangumi 关联的优先
            if (candidate.bangumiId != null) return candidate;
            best ??= candidate;
          }
        }
      }
    }
    return best;
  }
}
