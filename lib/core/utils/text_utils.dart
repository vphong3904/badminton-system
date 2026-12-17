/// Bỏ dấu tiếng Việt để tìm kiếm không phân biệt dấu / hoa thường.
/// Xử lý cả chữ dựng sẵn (á) lẫn chữ tổ hợp (a + dấu rời), và đ → d.
String removeDiacritics(String value) {
  final buffer = StringBuffer();
  for (final rune in value.toLowerCase().trim().runes) {
    // Bỏ các dấu rời (U+0300–U+036F) khi bàn phím gõ dạng tổ hợp.
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    final character = String.fromCharCode(rune);
    buffer.write(_diacriticMap[character] ?? character);
  }
  return buffer.toString();
}

const _diacriticGroups = <String, String>{
  'a': 'áàảãạăắằẳẵặâấầẩẫậ',
  'e': 'éèẻẽẹêếềểễệ',
  'i': 'íìỉĩị',
  'o': 'óòỏõọôốồổỗộơớờởỡợ',
  'u': 'úùủũụưứừửữự',
  'y': 'ýỳỷỹỵ',
  'd': 'đ',
};

final Map<String, String> _diacriticMap = {
  for (final entry in _diacriticGroups.entries)
    for (final character in entry.value.split('')) character: entry.key,
};

/// Chuẩn hoá chuỗi để so khớp: bỏ dấu, thường hoá, gộp khoảng trắng.
String normalizeSearch(String value) =>
    removeDiacritics(value).replaceAll(RegExp(r'\s+'), ' ');

/// Khớp ngay khi gõ, bất kể có dấu hay không.
/// Mỗi từ trong [query] phải xuất hiện ở đâu đó trong các [fields]
/// (không cần đúng thứ tự). [query] rỗng → luôn khớp.
bool matchesSearch(String query, Iterable<String?> fields) {
  final normalizedQuery = normalizeSearch(query);
  if (normalizedQuery.isEmpty) return true;
  final haystack = normalizeSearch(fields.whereType<String>().join(' '));
  return normalizedQuery.split(' ').every(haystack.contains);
}

/// Họ tên gửi lên backend: bỏ khoảng trắng thừa (backend cũng chuẩn hoá như vậy).
String normalizeFullName(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');
