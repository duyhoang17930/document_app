sealed class DocumentLocation {
  const DocumentLocation();
}

final class SandboxLocation extends DocumentLocation {
  const SandboxLocation(this.path);

  final String path;
}

final class ExternalLocation extends DocumentLocation {
  const ExternalLocation({required this.uri, this.persistedGrant});

  final Uri uri;
  final String? persistedGrant;
}

final class MissingLocation extends DocumentLocation {
  const MissingLocation(this.previousDescription);

  final String previousDescription;
}
