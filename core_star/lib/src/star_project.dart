/// The app asking for a star.
final class StarProject {
  const StarProject({
    required this.appName,
    required this.owner,
    required this.repo,
  });

  /// The name the card calls the app by.
  final String appName;

  /// The GitHub repository to star, `owner/repo`.
  final String owner;
  final String repo;

  Uri get page => Uri.https('github.com', '/$owner/$repo');
}
