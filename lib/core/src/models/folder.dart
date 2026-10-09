class Folder {
  const Folder({required this.id, required this.name, this.parentId});

  final String id;
  final String name;
  final String? parentId;

  Folder copyWith({String? name, String? parentId}) {
    return Folder(
      id: id,
      name: name ?? this.name,
      parentId: parentId ?? this.parentId,
    );
  }
}
