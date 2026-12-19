class Publication {
  final int id;
  final String title, type, yearLabel;
  final int version;
  Publication({required this.id, required this.title, required this.type,
    required this.yearLabel, required this.version});
  factory Publication.fromMap(Map<String, dynamic> m) => Publication(
    id: (m['id'] as num).toInt(), title: '${m['title'] ?? ''}',
    type: '${m['type'] ?? ''}', yearLabel: '${m['year_label'] ?? ''}',
    version: (m['version'] as num?)?.toInt() ?? 1);
}

class LawSection {
  final int id, publicationId;
  final int? parentId;
  final String sectionNo, title, contentHtml, tags, status;
  final int sortOrder;
  LawSection({required this.id, required this.publicationId, this.parentId,
    required this.sectionNo, required this.title, required this.contentHtml,
    required this.tags, required this.status, required this.sortOrder});
  factory LawSection.fromMap(Map<String, dynamic> m) => LawSection(
    id: (m['id'] as num).toInt(),
    publicationId: (m['publication_id'] as num).toInt(),
    parentId: m['parent_id'] == null ? null : (m['parent_id'] as num).toInt(),
    sectionNo: '${m['section_no'] ?? ''}', title: '${m['title'] ?? ''}',
    contentHtml: '${m['content_html'] ?? ''}', tags: '${m['tags'] ?? ''}',
    status: '${m['status'] ?? 'active'}',
    sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0);
}

class CalculatorRule {
  final int id, version;
  final String key, title, payloadJson;
  CalculatorRule({required this.id, required this.version, required this.key,
    required this.title, required this.payloadJson});
  factory CalculatorRule.fromMap(Map<String, dynamic> m) => CalculatorRule(
    id: (m['id'] as num).toInt(),
    version: (m['version'] as num?)?.toInt() ?? 1,
    key: '${m['rule_key'] ?? ''}', title: '${m['title'] ?? ''}',
    payloadJson: '${m['payload_json'] ?? '{}'}');
}
